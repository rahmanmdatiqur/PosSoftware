using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using PosSoftware.Data;
using PosSoftware.Services;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;

namespace PosSoftware.Controllers.Api
{
    [ApiController]
    [Route("api/auth")]
    public class AuthApiController : ControllerBase
    {
        private readonly ApplicationDbContext _context;
        private readonly IConfiguration _config;
        private readonly ICompanyService _companyService;

        public AuthApiController(ApplicationDbContext context, IConfiguration config, ICompanyService companyService)
        {
            _context = context;
            _config = config;
            _companyService = companyService;
        }

        public record LoginRequest(string Username, string Password);

        [HttpPost("login")]
        [AllowAnonymous]
        public async Task<IActionResult> Login([FromBody] LoginRequest req)
        {
            if (string.IsNullOrWhiteSpace(req.Username) || string.IsNullOrWhiteSpace(req.Password))
                return BadRequest(new { message = "Username and password are required." });

            var user = await _context.Users
                .Include(u => u.Role)
                .FirstOrDefaultAsync(u => u.Username == req.Username.Trim() && u.IsActive);

            if (user == null || !PasswordHasher.VerifyPassword(req.Password, user.PasswordHash, user.Salt))
                return Unauthorized(new { message = "Invalid username or password." });

            var jwtKey = _config["Jwt:Key"] ?? "PosSoftware_ASM_Enterprise_Secret_Key_2026_Secure_32Chars!";
            var jwtIssuer = _config["Jwt:Issuer"] ?? "PosSoftwareApi";
            var jwtAudience = _config["Jwt:Audience"] ?? "PosMobileApp";

            var claims = new[]
            {
                new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
                new Claim(ClaimTypes.Name, user.Username),
                new Claim(ClaimTypes.GivenName, user.FullName),
                new Claim(ClaimTypes.Role, user.Role?.RoleName ?? "Cashier"),
                new Claim("RoleId", user.RoleId.ToString())
            };

            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey));
            var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);
            var token = new JwtSecurityToken(
                issuer: jwtIssuer,
                audience: jwtAudience,
                claims: claims,
                expires: DateTime.UtcNow.AddDays(7),
                signingCredentials: creds
            );

            var company = await _companyService.GetActiveCompanyAsync();

            return Ok(new
            {
                Token = new JwtSecurityTokenHandler().WriteToken(token),
                User = new
                {
                    user.Id,
                    user.Username,
                    user.FullName,
                    Role = user.Role?.RoleName ?? "Cashier"
                },
                Company = new
                {
                    company.Id,
                    company.CompanyCode,
                    company.CompanyName,
                    company.Address,
                    company.Phone,
                    company.Email
                }
            });
        }

        [HttpGet("me")]
        [Authorize(AuthenticationSchemes = JwtBearerDefaults.AuthenticationScheme)]
        public async Task<IActionResult> Me()
        {
            var company = await _companyService.GetActiveCompanyAsync();
            return Ok(new
            {
                Username = User.Identity?.Name,
                FullName = User.FindFirstValue(ClaimTypes.GivenName),
                Role = User.FindFirstValue(ClaimTypes.Role),
                Company = company
            });
        }
    }
}
