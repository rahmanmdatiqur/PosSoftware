using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using PosSoftware.Data;
using PosSoftware.Models.Entities;
using PosSoftware.Services;
using System.Security.Claims;

namespace PosSoftware.Controllers.Api
{
    [ApiController]
    [Authorize(AuthenticationSchemes = JwtBearerDefaults.AuthenticationScheme)]
    public class PurchaseApiController : ControllerBase
    {
        private readonly ApplicationDbContext _context;
        private readonly IInventoryService _inventoryService;
        private readonly INumberSequenceService _sequenceService;

        public PurchaseApiController(ApplicationDbContext context, IInventoryService inventoryService, INumberSequenceService sequenceService)
        {
            _context = context;
            _inventoryService = inventoryService;
            _sequenceService = sequenceService;
        }

        [HttpGet("api/suppliers")]
        public async Task<IActionResult> GetSuppliers()
        {
            var list = await _context.Suppliers
                .Where(s => s.IsActive)
                .OrderBy(s => s.Name)
                .Select(s => new { s.Id, s.Name, s.Phone, s.Address })
                .ToListAsync();
            return Ok(list);
        }

        [HttpGet("api/purchases")]
        public async Task<IActionResult> GetPurchases([FromQuery] string? search)
        {
            var q = _context.Purchases.Include(p => p.Supplier).AsQueryable();

            if (!string.IsNullOrWhiteSpace(search))
            {
                var term = search.Trim().ToLower();
                q = q.Where(p => p.PurchaseNo.ToLower().Contains(term)
                              || (p.Supplier != null && p.Supplier.Name.ToLower().Contains(term)));
            }

            var list = await q
                .OrderByDescending(p => p.Id)
                .Take(100)
                .Select(p => new
                {
                    p.Id,
                    p.PurchaseNo,
                    p.PurchaseDate,
                    SupplierName = p.Supplier != null ? p.Supplier.Name : "Supplier",
                    p.TotalQty,
                    p.TotalAmount,
                    p.PaidAmount,
                    p.DueAmount,
                    p.IsPosted
                })
                .ToListAsync();

            return Ok(list);
        }

        [HttpGet("api/reports/purchases")]
        public async Task<IActionResult> GetPurchaseReport([FromQuery] DateTime? startDate, [FromQuery] DateTime? endDate)
        {
            var start = (startDate ?? DateTime.UtcNow.AddDays(-30)).Date;
            var end = (endDate ?? DateTime.UtcNow).Date.AddDays(1).AddTicks(-1);

            var purchases = await _context.Purchases
                .Include(p => p.Supplier)
                .Where(p => p.PurchaseDate >= start && p.PurchaseDate <= end)
                .OrderByDescending(p => p.PurchaseDate)
                .Select(p => new
                {
                    p.Id,
                    p.PurchaseNo,
                    p.PurchaseDate,
                    SupplierName = p.Supplier != null ? p.Supplier.Name : "Supplier",
                    p.TotalQty,
                    p.SubTotal,
                    p.DiscountAmount,
                    p.TotalAmount,
                    p.PaidAmount,
                    p.DueAmount
                })
                .ToListAsync();

            return Ok(new
            {
                StartDate = start,
                EndDate = end,
                TotalOrders = purchases.Count,
                TotalQty = purchases.Sum(p => p.TotalQty),
                TotalAmount = purchases.Sum(p => p.TotalAmount),
                TotalDiscount = purchases.Sum(p => p.DiscountAmount),
                TotalPaid = purchases.Sum(p => p.PaidAmount),
                TotalDue = purchases.Sum(p => p.DueAmount),
                Purchases = purchases
            });
        }

        [HttpGet("api/purchases/{id}")]
        public async Task<IActionResult> GetPurchaseDetail(int id)
        {
            var p = await _context.Purchases
                .Include(x => x.Supplier)
                .Include(x => x.PurchaseItems)
                .FirstOrDefaultAsync(x => x.Id == id);
            if (p == null) return NotFound();

            return Ok(new
            {
                p.Id,
                p.PurchaseNo,
                p.PurchaseDate,
                p.SupplierId,
                SupplierName = p.Supplier?.Name ?? "Supplier",
                p.TotalQty,
                p.SubTotal,
                p.DiscountAmount,
                p.TotalAmount,
                p.PaidAmount,
                p.DueAmount,
                p.IsPosted,
                p.Notes,
                Items = p.PurchaseItems.Select(i => new
                {
                    i.ProductId,
                    i.ProductName,
                    i.ProductCode,
                    i.Quantity,
                    i.UnitPrice,
                    i.TotalAmount
                })
            });
        }

        public record MobilePurchaseItemDto(int ProductId, int Quantity, decimal UnitPrice);
        public record CreateMobilePurchaseRequest(int SupplierId, decimal DiscountAmount, decimal PaidAmount, string? Notes, bool IsPosted, List<MobilePurchaseItemDto> Items);

        [HttpPost("api/purchases")]
        public async Task<IActionResult> CreatePurchase([FromBody] CreateMobilePurchaseRequest req)
        {
            if (req.Items == null || !req.Items.Any())
                return BadRequest(new { message = "At least one item is required." });

            int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int userId);
            if (userId <= 0) userId = 1;

            var purchaseNo = await _sequenceService.GetNextPurchaseNumberAsync();
            var supplier = await _context.Suppliers.FindAsync(req.SupplierId);

            int totalQty = 0;
            decimal subTotal = 0;
            var purchaseItems = new List<PurchaseItem>();

            foreach (var item in req.Items)
            {
                var prod = await _context.Products.FindAsync(item.ProductId);
                if (prod == null) continue;

                decimal lineTotal = item.Quantity * item.UnitPrice;
                totalQty += item.Quantity;
                subTotal += lineTotal;

                purchaseItems.Add(new PurchaseItem
                {
                    ProductId = prod.Id,
                    ProductName = prod.Name,
                    ProductCode = prod.SKU,
                    Quantity = item.Quantity,
                    UnitPrice = item.UnitPrice,
                    TotalAmount = lineTotal
                });
            }

            decimal totalAmount = Math.Max(0, subTotal - req.DiscountAmount);
            decimal dueAmount = Math.Max(0, totalAmount - req.PaidAmount);

            var purchase = new Purchase
            {
                PurchaseNo = purchaseNo,
                PurchaseDate = DateTime.UtcNow,
                ReceiveDate = DateTime.UtcNow,
                SupplierId = supplier?.Id ?? 1,
                TotalQty = totalQty,
                SubTotal = subTotal,
                DiscountAmount = req.DiscountAmount,
                TotalAmount = totalAmount,
                PaidAmount = req.PaidAmount,
                DueAmount = dueAmount,
                Status = req.IsPosted ? "Posted" : "Unposted",
                IsPosted = req.IsPosted,
                Notes = req.Notes,
                CreatedByUserId = userId,
                PurchaseItems = purchaseItems
            };

            _context.Purchases.Add(purchase);
            await _context.SaveChangesAsync();

            if (req.IsPosted)
            {
                foreach (var item in purchaseItems)
                {
                    await _inventoryService.AddStockAsync(item.ProductId, item.Quantity, purchaseNo, "Mobile App Purchase", userId);
                }
            }
            await _sequenceService.UpdateLastPurchaseNumberAsync(purchaseNo);

            return Ok(new
            {
                purchase.Id,
                purchase.PurchaseNo,
                purchase.TotalAmount,
                Message = $"Purchase {purchaseNo} saved successfully!"
            });
        }

        [HttpPut("api/purchases/{id}")]
        public async Task<IActionResult> UpdatePurchase(int id, [FromBody] CreateMobilePurchaseRequest req)
        {
            var purchase = await _context.Purchases.Include(p => p.PurchaseItems).FirstOrDefaultAsync(p => p.Id == id);
            if (purchase == null) return NotFound(new { message = "Purchase not found." });
            if (purchase.IsPosted) return BadRequest(new { message = "Posted purchase cannot be edited." });
            if (req.Items == null || !req.Items.Any()) return BadRequest(new { message = "At least one item is required." });

            int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int userId);
            if (userId <= 0) userId = 1;

            _context.PurchaseItems.RemoveRange(purchase.PurchaseItems);
            var supplier = await _context.Suppliers.FindAsync(req.SupplierId);

            int totalQty = 0;
            decimal subTotal = 0;
            var newItems = new List<PurchaseItem>();
            foreach (var item in req.Items)
            {
                var prod = await _context.Products.FindAsync(item.ProductId);
                if (prod == null) continue;
                decimal lineTotal = item.Quantity * item.UnitPrice;
                totalQty += item.Quantity;
                subTotal += lineTotal;
                newItems.Add(new PurchaseItem
                {
                    PurchaseId = purchase.Id,
                    ProductId = prod.Id,
                    ProductName = prod.Name,
                    ProductCode = prod.SKU,
                    Quantity = item.Quantity,
                    UnitPrice = item.UnitPrice,
                    TotalAmount = lineTotal
                });
            }

            decimal totalAmount = Math.Max(0, subTotal - req.DiscountAmount);
            purchase.SupplierId = supplier?.Id ?? purchase.SupplierId;
            purchase.TotalQty = totalQty;
            purchase.SubTotal = subTotal;
            purchase.DiscountAmount = req.DiscountAmount;
            purchase.TotalAmount = totalAmount;
            purchase.PaidAmount = req.PaidAmount;
            purchase.DueAmount = Math.Max(0, totalAmount - req.PaidAmount);
            purchase.Status = req.IsPosted ? "Posted" : "Unposted";
            purchase.IsPosted = req.IsPosted;
            purchase.Notes = req.Notes;
            purchase.PurchaseItems = newItems;

            await _context.SaveChangesAsync();
            if (req.IsPosted)
            {
                foreach (var item in newItems)
                {
                    await _inventoryService.AddStockAsync(item.ProductId, item.Quantity, purchase.PurchaseNo, "Mobile App Purchase", userId);
                }
            }
            return Ok(new { purchase.Id, purchase.PurchaseNo, Message = $"Purchase {purchase.PurchaseNo} updated!" });
        }

        [HttpPost("api/purchases/{id}/post")]
        public async Task<IActionResult> PostPurchase(int id)
        {
            var purchase = await _context.Purchases.Include(p => p.PurchaseItems).FirstOrDefaultAsync(p => p.Id == id);
            if (purchase == null) return NotFound(new { message = "Purchase not found." });
            if (purchase.IsPosted) return BadRequest(new { message = "Already posted." });

            int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int userId);
            if (userId <= 0) userId = 1;

            purchase.IsPosted = true;
            purchase.Status = "Posted";
            await _context.SaveChangesAsync();

            foreach (var item in purchase.PurchaseItems)
            {
                await _inventoryService.AddStockAsync(item.ProductId, item.Quantity, purchase.PurchaseNo, "Mobile App Purchase Post", userId);
            }
            return Ok(new { Message = $"Purchase {purchase.PurchaseNo} posted and stock added!" });
        }
    }
}
