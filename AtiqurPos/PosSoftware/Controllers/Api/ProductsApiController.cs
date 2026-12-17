using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using PosSoftware.Data;
using PosSoftware.Services;

namespace PosSoftware.Controllers.Api
{
    [ApiController]
    [Authorize(AuthenticationSchemes = JwtBearerDefaults.AuthenticationScheme)]
    public class ProductsApiController : ControllerBase
    {
        private readonly ApplicationDbContext _context;
        private readonly ICompanyService _companyService;

        public ProductsApiController(ApplicationDbContext context, ICompanyService companyService)
        {
            _context = context;
            _companyService = companyService;
        }

        private async Task<object> BuildPeriodStatsAsync()
        {
            var today = DateTime.UtcNow.Date;
            var monthStart = new DateTime(today.Year, today.Month, 1);
            var threeMonthsStart = today.AddMonths(-3);
            var yearStart = new DateTime(today.Year, 1, 1);

            async Task<object> calc(DateTime? from)
            {
                var sq = _context.Sales.AsQueryable();
                var pq = _context.Purchases.AsQueryable();
                if (from.HasValue)
                {
                    sq = sq.Where(s => s.SaleDate >= from.Value);
                    pq = pq.Where(p => p.PurchaseDate >= from.Value);
                }
                return new
                {
                    Sales = await sq.SumAsync(s => (decimal?)s.FinalPayable) ?? 0,
                    SalesCount = await sq.CountAsync(),
                    Purchases = await pq.SumAsync(p => (decimal?)p.TotalAmount) ?? 0,
                    PurchasesCount = await pq.CountAsync()
                };
            }

            return new
            {
                daily = await calc(today),
                this_month = await calc(monthStart),
                last_3_months = await calc(threeMonthsStart),
                this_year = await calc(yearStart),
                all_time = await calc(null)
            };
        }

        [HttpGet("api/dashboard")]
        public async Task<IActionResult> GetDashboard()
        {
            var today = DateTime.UtcNow.Date;
            var company = await _companyService.GetActiveCompanyAsync();

            var todaySales = await _context.Sales
                .Where(s => s.SaleDate >= today)
                .SumAsync(s => (decimal?)s.FinalPayable) ?? 0;

            var totalSalesCount = await _context.Sales.CountAsync();
            var totalPurchasesCount = await _context.Purchases.CountAsync();
            var totalProducts = await _context.Products.CountAsync(p => p.IsActive);
            var lowStockCount = await _context.Products.CountAsync(p => p.IsActive && p.CurrentStock <= p.MinAlertStock);
            var totalStockQty = await _context.Products.Where(p => p.IsActive).SumAsync(p => (int?)p.CurrentStock) ?? 0;
            var periods = await BuildPeriodStatsAsync();

            return Ok(new
            {
                Company = new
                {
                    company.CompanyCode,
                    company.CompanyName,
                    company.Address,
                    company.Phone,
                    company.Email
                },
                TodaySales = todaySales,
                TotalSalesCount = totalSalesCount,
                TotalPurchasesCount = totalPurchasesCount,
                TotalProducts = totalProducts,
                LowStockCount = lowStockCount,
                TotalStockQty = totalStockQty,
                Periods = periods
            });
        }

        [HttpGet("api/categories")]
        public async Task<IActionResult> GetCategories()
        {
            var categories = await _context.Categories
                .Where(c => c.IsActive)
                .OrderBy(c => c.Name)
                .Select(c => new
                {
                    c.Id,
                    c.Name,
                    ProductCount = c.Products.Count(p => p.IsActive)
                })
                .ToListAsync();

            return Ok(categories);
        }

        [HttpGet("api/products")]
        public async Task<IActionResult> GetProducts([FromQuery] int? categoryId, [FromQuery] string? search)
        {
            var q = _context.Products
                .Include(p => p.Category)
                .Include(p => p.Unit)
                .Where(p => p.IsActive)
                .AsQueryable();

            if (categoryId.HasValue && categoryId.Value > 0)
                q = q.Where(p => p.CategoryId == categoryId.Value);

            if (!string.IsNullOrWhiteSpace(search))
            {
                var term = search.Trim().ToLower();
                q = q.Where(p => p.Name.ToLower().Contains(term)
                              || p.SKU.ToLower().Contains(term)
                              || p.Barcode.ToLower().Contains(term)
                              || (p.GenericName != null && p.GenericName.ToLower().Contains(term)));
            }

            var items = await q
                .OrderBy(p => p.Category != null ? p.Category.Name : "")
                .ThenBy(p => p.SortOrder)
                .ThenBy(p => p.Name)
                .Select(p => new
                {
                    p.Id,
                    p.SKU,
                    p.Barcode,
                    p.Name,
                    p.GenericName,
                    p.CategoryId,
                    CategoryName = p.Category != null ? p.Category.Name : "General",
                    UnitShortCode = p.Unit != null ? p.Unit.ShortCode : "PCS",
                    p.CostPrice,
                    p.SellingPrice,
                    p.MRP,
                    p.CurrentStock,
                    p.MinAlertStock,
                    p.ImageUrl
                })
                .ToListAsync();

            return Ok(items);
        }

        [HttpGet("api/bootstrap")]
        public async Task<IActionResult> GetBootstrap()
        {
            var today = DateTime.UtcNow.Date;
            var company = await _companyService.GetActiveCompanyAsync();

            var todaySales = await _context.Sales.Where(s => s.SaleDate >= today).SumAsync(s => (decimal?)s.FinalPayable) ?? 0;
            var totalSalesCount = await _context.Sales.CountAsync();
            var totalPurchasesCount = await _context.Purchases.CountAsync();
            var totalProducts = await _context.Products.CountAsync(p => p.IsActive);
            var lowStockCount = await _context.Products.CountAsync(p => p.IsActive && p.CurrentStock <= p.MinAlertStock);
            var totalStockQty = await _context.Products.Where(p => p.IsActive).SumAsync(p => (int?)p.CurrentStock) ?? 0;

            var categories = await _context.Categories.Where(c => c.IsActive).OrderBy(c => c.Name)
                .Select(c => new { c.Id, c.Name, ProductCount = c.Products.Count(p => p.IsActive) }).ToListAsync();

            var products = await _context.Products.Include(p => p.Category).Include(p => p.Unit).Where(p => p.IsActive)
                .OrderBy(p => p.Category != null ? p.Category.Name : "").ThenBy(p => p.SortOrder).ThenBy(p => p.Name)
                .Select(p => new
                {
                    p.Id, p.SKU, p.Barcode, p.Name, p.GenericName, p.CategoryId,
                    CategoryName = p.Category != null ? p.Category.Name : "General",
                    UnitShortCode = p.Unit != null ? p.Unit.ShortCode : "PCS",
                    p.CostPrice, p.SellingPrice, p.MRP, p.CurrentStock, p.MinAlertStock, p.ImageUrl
                }).ToListAsync();

            var customers = await _context.Customers.Where(c => c.IsActive).OrderBy(c => c.Name)
                .Select(c => new { c.Id, c.Name, c.Phone, c.Address }).ToListAsync();

            var suppliers = await _context.Suppliers.Where(s => s.IsActive).OrderBy(s => s.Name)
                .Select(s => new { s.Id, s.Name, s.Phone, s.Address }).ToListAsync();

            var units = await _context.Units.Where(u => u.IsActive).OrderBy(u => u.Name)
                .Select(u => new { u.Id, u.Name, u.ShortCode }).ToListAsync();

            var sales = await _context.Sales.Include(s => s.Customer).OrderByDescending(s => s.Id).Take(100)
                .Select(s => new
                {
                    s.Id, s.InvoiceNumber, s.SaleDate,
                    CustomerName = s.Customer != null ? s.Customer.Name : s.CustomerType,
                    s.SubTotal, s.DiscountAmount, s.FinalPayable, s.PaidAmount, s.DuesAmount, s.PaymentMethod, s.IsPosted
                }).ToListAsync();

            var purchases = await _context.Purchases.Include(p => p.Supplier).OrderByDescending(p => p.Id).Take(100)
                .Select(p => new
                {
                    p.Id, p.PurchaseNo, p.PurchaseDate,
                    SupplierName = p.Supplier != null ? p.Supplier.Name : "Supplier",
                    p.TotalQty, p.TotalAmount, p.PaidAmount, p.DueAmount, p.IsPosted
                }).ToListAsync();

            var users = await _context.Users.Include(u => u.Role).OrderBy(u => u.Id)
                .Select(u => new
                {
                    u.Id, u.Username, u.FullName, u.Email, u.Phone, u.RoleId,
                    RoleName = u.Role != null ? u.Role.RoleName : "User", u.IsActive
                }).ToListAsync();

            var roles = await _context.Roles.Where(r => r.IsActive).OrderBy(r => r.Id)
                .Select(r => new { r.Id, r.RoleName }).ToListAsync();

            var periods = await BuildPeriodStatsAsync();

            return Ok(new
            {
                Dashboard = new
                {
                    Company = new { company.Id, company.CompanyCode, company.CompanyName, company.Address, company.Phone, company.Email, company.Website, company.InvoiceFooterNote },
                    TodaySales = todaySales,
                    TotalSalesCount = totalSalesCount,
                    TotalPurchasesCount = totalPurchasesCount,
                    TotalProducts = totalProducts,
                    LowStockCount = lowStockCount,
                    TotalStockQty = totalStockQty,
                    Periods = periods
                },
                Company = company,
                Categories = categories,
                Products = products,
                Customers = customers,
                Suppliers = suppliers,
                Units = units,
                Sales = sales,
                Purchases = purchases,
                Users = users,
                Roles = roles
            });
        }
    }
}
