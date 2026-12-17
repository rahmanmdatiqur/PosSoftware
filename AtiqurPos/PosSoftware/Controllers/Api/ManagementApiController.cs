using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using PosSoftware.Data;
using PosSoftware.Models.Entities;
using PosSoftware.Models.ViewModels;
using PosSoftware.Services;

namespace PosSoftware.Controllers.Api
{
    [ApiController]
    [Authorize(AuthenticationSchemes = JwtBearerDefaults.AuthenticationScheme)]
    public class ManagementApiController : ControllerBase
    {
        private readonly ApplicationDbContext _context;
        private readonly ICompanyService _companyService;
        private readonly IPermissionService _permissionService;
        private readonly IWebHostEnvironment _env;

        public ManagementApiController(ApplicationDbContext context, ICompanyService companyService, IPermissionService permissionService, IWebHostEnvironment env)
        {
            _context = context;
            _companyService = companyService;
            _permissionService = permissionService;
            _env = env;
        }

        public record CategoryReq(string Name, string? Description);
        [HttpPost("api/categories")]
        public async Task<IActionResult> CreateCategory([FromBody] CategoryReq req)
        {
            if (string.IsNullOrWhiteSpace(req.Name)) return BadRequest(new { message = "Category name is required." });
            var cat = new Category { Name = req.Name.Trim(), Description = req.Description?.Trim(), IsActive = true };
            _context.Categories.Add(cat);
            await _context.SaveChangesAsync();
            return Ok(new { cat.Id, cat.Name, Message = "Category added!" });
        }

        [HttpPut("api/categories/{id}")]
        public async Task<IActionResult> UpdateCategory(int id, [FromBody] CategoryReq req)
        {
            var cat = await _context.Categories.FindAsync(id);
            if (cat == null) return NotFound(new { message = "Category not found." });
            cat.Name = req.Name.Trim();
            cat.Description = req.Description?.Trim();
            await _context.SaveChangesAsync();
            return Ok(new { cat.Id, cat.Name, Message = "Category updated!" });
        }

        [HttpGet("api/units")]
        public async Task<IActionResult> GetUnits()
        {
            var list = await _context.Units.Where(u => u.IsActive).OrderBy(u => u.Name)
                .Select(u => new { u.Id, u.Name, u.ShortCode }).ToListAsync();
            return Ok(list);
        }

        public record ProductReq(string Name, string? SKU, string? Barcode, int CategoryId, int UnitId, decimal CostPrice, decimal SellingPrice, decimal MRP, int CurrentStock, string? ImageUrl);

        [HttpPost("api/products/upload-image")]
        public async Task<IActionResult> UploadProductImage(IFormFile file)
        {
            if (file == null || file.Length == 0)
                return BadRequest(new { message = "No image file provided." });

            var uploadsFolder = Path.Combine(_env.WebRootPath, "uploads", "products");
            if (!Directory.Exists(uploadsFolder)) Directory.CreateDirectory(uploadsFolder);

            var uniqueName = $"{Guid.NewGuid():N}_{Path.GetFileName(file.FileName)}";
            var filePath = Path.Combine(uploadsFolder, uniqueName);
            using (var stream = new FileStream(filePath, FileMode.Create))
            {
                await file.CopyToAsync(stream);
            }

            return Ok(new { ImageUrl = $"/uploads/products/{uniqueName}" });
        }

        [HttpPost("api/products")]
        public async Task<IActionResult> CreateProduct([FromBody] ProductReq req)
        {
            if (string.IsNullOrWhiteSpace(req.Name)) return BadRequest(new { message = "Product name is required." });
            var code = string.IsNullOrWhiteSpace(req.SKU) ? $"PRD-{DateTime.UtcNow:yyMMddHHmmss}" : req.SKU.Trim();
            var barcode = string.IsNullOrWhiteSpace(req.Barcode) ? code : req.Barcode.Trim();

            var prod = new Product
            {
                Name = req.Name.Trim(),
                SKU = code,
                Barcode = barcode,
                CategoryId = req.CategoryId,
                UnitId = req.UnitId > 0 ? req.UnitId : 1,
                CostPrice = req.CostPrice,
                SellingPrice = req.SellingPrice,
                MRP = req.MRP,
                CurrentStock = req.CurrentStock,
                MinAlertStock = 10,
                ImageUrl = string.IsNullOrWhiteSpace(req.ImageUrl) ? "/uploads/products/pharma-item.svg" : req.ImageUrl,
                IsActive = true,
                CreatedAt = DateTime.UtcNow
            };
            _context.Products.Add(prod);
            await _context.SaveChangesAsync();
            return Ok(new { prod.Id, prod.Name, prod.SKU, Message = "Product added!" });
        }

        [HttpPut("api/products/{id}")]
        public async Task<IActionResult> UpdateProduct(int id, [FromBody] ProductReq req)
        {
            var prod = await _context.Products.FindAsync(id);
            if (prod == null) return NotFound(new { message = "Product not found." });

            prod.Name = req.Name.Trim();
            if (!string.IsNullOrWhiteSpace(req.SKU)) prod.SKU = req.SKU.Trim();
            if (!string.IsNullOrWhiteSpace(req.Barcode)) prod.Barcode = req.Barcode.Trim();
            prod.CategoryId = req.CategoryId;
            prod.UnitId = req.UnitId > 0 ? req.UnitId : prod.UnitId;
            prod.CostPrice = req.CostPrice;
            prod.SellingPrice = req.SellingPrice;
            prod.MRP = req.MRP;
            if (!string.IsNullOrWhiteSpace(req.ImageUrl)) prod.ImageUrl = req.ImageUrl;

            await _context.SaveChangesAsync();
            return Ok(new { prod.Id, prod.Name, Message = "Product updated!" });
        }

        public record ContactReq(string Name, string? Phone, string? Email, string? Address);
        [HttpPost("api/customers")]
        public async Task<IActionResult> CreateCustomer([FromBody] ContactReq req)
        {
            if (string.IsNullOrWhiteSpace(req.Name)) return BadRequest(new { message = "Customer name is required." });
            var c = new Customer { Name = req.Name.Trim(), Phone = req.Phone?.Trim(), Email = req.Email?.Trim(), Address = req.Address?.Trim(), IsActive = true, CreatedAt = DateTime.UtcNow };
            _context.Customers.Add(c);
            await _context.SaveChangesAsync();
            return Ok(new { c.Id, c.Name, Message = "Customer added!" });
        }

        [HttpPut("api/customers/{id}")]
        public async Task<IActionResult> UpdateCustomer(int id, [FromBody] ContactReq req)
        {
            var c = await _context.Customers.FindAsync(id);
            if (c == null) return NotFound(new { message = "Customer not found." });
            c.Name = req.Name.Trim();
            c.Phone = req.Phone?.Trim();
            c.Email = req.Email?.Trim();
            c.Address = req.Address?.Trim();
            await _context.SaveChangesAsync();
            return Ok(new { c.Id, c.Name, Message = "Customer updated!" });
        }

        [HttpPost("api/suppliers")]
        public async Task<IActionResult> CreateSupplier([FromBody] ContactReq req)
        {
            if (string.IsNullOrWhiteSpace(req.Name)) return BadRequest(new { message = "Supplier name is required." });
            var s = new Supplier { Name = req.Name.Trim(), Phone = req.Phone?.Trim(), Email = req.Email?.Trim(), Address = req.Address?.Trim(), IsActive = true, CreatedAt = DateTime.UtcNow };
            _context.Suppliers.Add(s);
            await _context.SaveChangesAsync();
            return Ok(new { s.Id, s.Name, Message = "Supplier added!" });
        }

        [HttpPut("api/suppliers/{id}")]
        public async Task<IActionResult> UpdateSupplier(int id, [FromBody] ContactReq req)
        {
            var s = await _context.Suppliers.FindAsync(id);
            if (s == null) return NotFound(new { message = "Supplier not found." });
            s.Name = req.Name.Trim();
            s.Phone = req.Phone?.Trim();
            s.Email = req.Email?.Trim();
            s.Address = req.Address?.Trim();
            await _context.SaveChangesAsync();
            return Ok(new { s.Id, s.Name, Message = "Supplier updated!" });
        }

        [HttpGet("api/company")]
        public async Task<IActionResult> GetCompany()
        {
            var c = await _companyService.GetActiveCompanyAsync();
            return Ok(c);
        }

        public record CompanyUpdateReq(int Id, string CompanyCode, string CompanyName, string? Address, string? Phone, string? Email, string? Website, string? InvoiceFooterNote);
        [HttpPut("api/company")]
        public async Task<IActionResult> UpdateCompany([FromBody] CompanyUpdateReq req)
        {
            var c = await _context.Companies.FindAsync(req.Id);
            if (c == null) return NotFound(new { message = "Company not found." });

            c.CompanyCode = req.CompanyCode.Trim().ToUpper();
            c.CompanyName = req.CompanyName.Trim();
            c.Address = req.Address?.Trim();
            c.Phone = req.Phone?.Trim();
            c.Email = req.Email?.Trim();
            c.Website = req.Website?.Trim();
            c.InvoiceFooterNote = req.InvoiceFooterNote?.Trim();
            c.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();
            return Ok(new { Message = "Company updated successfully!" });
        }

        [HttpGet("api/roles")]
        public async Task<IActionResult> GetRoles()
        {
            var roles = await _context.Roles.Where(r => r.IsActive).OrderBy(r => r.Id)
                .Select(r => new { r.Id, r.RoleName }).ToListAsync();
            return Ok(roles);
        }

        [HttpGet("api/users")]
        public async Task<IActionResult> GetUsers()
        {
            var users = await _context.Users.Include(u => u.Role)
                .OrderBy(u => u.Id)
                .Select(u => new
                {
                    u.Id,
                    u.Username,
                    u.FullName,
                    u.Email,
                    u.Phone,
                    u.RoleId,
                    RoleName = u.Role != null ? u.Role.RoleName : "User",
                    u.IsActive
                }).ToListAsync();
            return Ok(users);
        }

        public record UserCreateReq(string Username, string FullName, string? Email, string? Phone, string Password, int RoleId, bool IsActive);
        [HttpPost("api/users")]
        public async Task<IActionResult> CreateUser([FromBody] UserCreateReq req)
        {
            if (string.IsNullOrWhiteSpace(req.Username) || string.IsNullOrWhiteSpace(req.FullName) || string.IsNullOrWhiteSpace(req.Password))
                return BadRequest(new { message = "Username, Full Name, and Password are required." });

            if (await _context.Users.AnyAsync(u => u.Username == req.Username.Trim()))
                return BadRequest(new { message = "Username already exists." });

            var (hash, salt) = PasswordHasher.HashPassword(req.Password);
            var user = new AppUser
            {
                Username = req.Username.Trim(),
                FullName = req.FullName.Trim(),
                Email = req.Email?.Trim(),
                Phone = req.Phone?.Trim(),
                PasswordHash = hash,
                Salt = salt,
                RoleId = req.RoleId > 0 ? req.RoleId : 1,
                IsActive = req.IsActive,
                CreatedAt = DateTime.UtcNow
            };
            _context.Users.Add(user);
            await _context.SaveChangesAsync();
            return Ok(new { user.Id, user.Username, Message = $"User '{user.Username}' created!" });
        }

        public record UserUpdateReq(string FullName, string? Email, string? Phone, string? Password, int RoleId, bool IsActive);
        [HttpPut("api/users/{id}")]
        public async Task<IActionResult> UpdateUser(int id, [FromBody] UserUpdateReq req)
        {
            var user = await _context.Users.FindAsync(id);
            if (user == null) return NotFound(new { message = "User not found." });

            user.FullName = req.FullName.Trim();
            user.Email = req.Email?.Trim();
            user.Phone = req.Phone?.Trim();
            user.RoleId = req.RoleId > 0 ? req.RoleId : user.RoleId;
            user.IsActive = req.IsActive;

            if (!string.IsNullOrWhiteSpace(req.Password))
            {
                var (hash, salt) = PasswordHasher.HashPassword(req.Password);
                user.PasswordHash = hash;
                user.Salt = salt;
            }

            await _context.SaveChangesAsync();
            return Ok(new { user.Id, user.Username, Message = $"User '{user.Username}' updated!" });
        }

        [HttpGet("api/permissions")]
        public async Task<IActionResult> GetPermissions([FromQuery] int? roleId)
        {
            var roles = await _context.Roles.Where(r => r.IsActive).OrderBy(r => r.Id)
                .Select(r => new { r.Id, r.RoleName }).ToListAsync();
            var selectedRoleId = roleId ?? roles.FirstOrDefault()?.Id ?? 1;

            var allPages = await _context.ModulePages.Where(p => p.IsActive)
                .OrderBy(p => p.ModuleName).ThenBy(p => p.SortOrder).ToListAsync();
            var rolePermissions = await _context.RolePermissions
                .Where(rp => rp.RoleId == selectedRoleId).ToListAsync();

            var rows = allPages.Select(page =>
            {
                var existing = rolePermissions.FirstOrDefault(rp => rp.AppModulePageId == page.Id);
                return new
                {
                    AppModulePageId = page.Id,
                    page.ModuleName,
                    page.DisplayName,
                    CanView = existing?.CanView ?? false,
                    CanCreate = existing?.CanCreate ?? false,
                    CanEdit = existing?.CanEdit ?? false,
                    CanDelete = existing?.CanDelete ?? false
                };
            }).ToList();

            return Ok(new { RoleId = selectedRoleId, Roles = roles, Rows = rows });
        }

        public record SavePermissionsReq(int RoleId, List<RolePermissionUpdateModel> Permissions);
        [HttpPost("api/permissions")]
        public async Task<IActionResult> SavePermissions([FromBody] SavePermissionsReq req)
        {
            if (req.RoleId <= 0) return BadRequest(new { message = "Invalid role." });
            await _permissionService.UpdateRolePermissionsAsync(req.RoleId, req.Permissions);
            return Ok(new { Message = "Role permissions updated successfully!" });
        }
    }
}
