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
    public class SalesApiController : ControllerBase
    {
        private readonly ApplicationDbContext _context;
        private readonly IInventoryService _inventoryService;
        private readonly INumberSequenceService _sequenceService;

        public SalesApiController(ApplicationDbContext context, IInventoryService inventoryService, INumberSequenceService sequenceService)
        {
            _context = context;
            _inventoryService = inventoryService;
            _sequenceService = sequenceService;
        }

        [HttpGet("api/customers")]
        public async Task<IActionResult> GetCustomers()
        {
            var list = await _context.Customers
                .Where(c => c.IsActive)
                .OrderBy(c => c.Name)
                .Select(c => new { c.Id, c.Name, c.Phone, c.Address })
                .ToListAsync();
            return Ok(list);
        }

        [HttpGet("api/sales")]
        public async Task<IActionResult> GetSales([FromQuery] string? search)
        {
            var q = _context.Sales.Include(s => s.Customer).AsQueryable();

            if (!string.IsNullOrWhiteSpace(search))
            {
                var term = search.Trim().ToLower();
                q = q.Where(s => s.InvoiceNumber.ToLower().Contains(term)
                              || (s.Customer != null && s.Customer.Name.ToLower().Contains(term)));
            }

            var list = await q
                .OrderByDescending(s => s.Id)
                .Take(100)
                .Select(s => new
                {
                    s.Id,
                    s.InvoiceNumber,
                    s.SaleDate,
                    CustomerName = s.Customer != null ? s.Customer.Name : s.CustomerType,
                    s.SubTotal,
                    s.DiscountAmount,
                    s.FinalPayable,
                    s.PaidAmount,
                    s.DuesAmount,
                    s.PaymentMethod,
                    s.IsPosted
                })
                .ToListAsync();

            return Ok(list);
        }

        [HttpGet("api/sales/{id}")]
        public async Task<IActionResult> GetSaleDetail(int id)
        {
            var sale = await _context.Sales
                .Include(s => s.Customer)
                .Include(s => s.SaleItems)
                .FirstOrDefaultAsync(s => s.Id == id);

            if (sale == null) return NotFound();

            return Ok(new
            {
                sale.Id,
                sale.InvoiceNumber,
                sale.SaleDate,
                CustomerName = sale.Customer?.Name ?? sale.CustomerType,
                sale.MobileNumber,
                sale.SubTotal,
                sale.DiscountAmount,
                sale.FinalPayable,
                sale.PaidAmount,
                sale.DuesAmount,
                sale.PaymentMethod,
                sale.IsPosted,
                Items = sale.SaleItems.Select(i => new
                {
                    i.ProductId,
                    i.ProductName,
                    i.Quantity,
                    i.UnitPrice,
                    i.DiscountAmount,
                    i.TotalAmount
                })
            });
        }

        [HttpGet("api/reports/sales")]
        public async Task<IActionResult> GetSalesReport([FromQuery] DateTime? startDate, [FromQuery] DateTime? endDate)
        {
            var start = (startDate ?? DateTime.UtcNow.AddDays(-30)).Date;
            var end = (endDate ?? DateTime.UtcNow).Date.AddDays(1).AddTicks(-1);

            var sales = await _context.Sales
                .Include(s => s.Customer)
                .Where(s => s.SaleDate >= start && s.SaleDate <= end)
                .OrderByDescending(s => s.SaleDate)
                .Select(s => new
                {
                    s.Id,
                    s.InvoiceNumber,
                    s.SaleDate,
                    CustomerName = s.Customer != null ? s.Customer.Name : s.CustomerType,
                    s.SubTotal,
                    s.DiscountAmount,
                    s.FinalPayable,
                    s.PaidAmount,
                    s.DuesAmount,
                    s.PaymentMethod
                })
                .ToListAsync();

            return Ok(new
            {
                StartDate = start,
                EndDate = end,
                TotalOrders = sales.Count,
                TotalSales = sales.Sum(s => s.FinalPayable),
                TotalDiscount = sales.Sum(s => s.DiscountAmount),
                TotalPaid = sales.Sum(s => s.PaidAmount),
                TotalDues = sales.Sum(s => s.DuesAmount),
                CashTotal = sales.Where(s => s.PaymentMethod == "Cash").Sum(s => s.FinalPayable),
                CardTotal = sales.Where(s => s.PaymentMethod == "Card").Sum(s => s.FinalPayable),
                MobileTotal = sales.Where(s => s.PaymentMethod == "Mobile" || s.PaymentMethod == "Mobile Banking").Sum(s => s.FinalPayable),
                Sales = sales
            });
        }

        public record MobileSaleItemDto(int ProductId, int Quantity, decimal UnitPrice, decimal DiscountAmount);
        public record CreateMobileSaleRequest(int CustomerId, string PaymentMethod, decimal PaidAmount, decimal ExtraDiscount, bool IsPosted, List<MobileSaleItemDto> Items);

        [HttpPost("api/sales")]
        public async Task<IActionResult> CreateSale([FromBody] CreateMobileSaleRequest req)
        {
            if (req.Items == null || !req.Items.Any())
                return BadRequest(new { message = "At least one item is required." });

            int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int userId);
            if (userId <= 0) userId = 1;

            if (req.IsPosted)
            {
                foreach (var item in req.Items)
                {
                    if (!await _inventoryService.HasSufficientStockAsync(item.ProductId, item.Quantity))
                    {
                        var prod = await _context.Products.FindAsync(item.ProductId);
                        return BadRequest(new { message = $"Insufficient stock for '{prod?.Name ?? "Product"}'." });
                    }
                }
            }

            var invoiceNo = await _sequenceService.GetNextInvoiceNumberAsync();
            var customer = await _context.Customers.FindAsync(req.CustomerId);

            decimal subTotal = 0;
            decimal itemDiscountTotal = 0;
            var saleItems = new List<SaleItem>();

            foreach (var item in req.Items)
            {
                var prod = await _context.Products.FindAsync(item.ProductId);
                if (prod == null) continue;

                decimal lineSub = item.Quantity * item.UnitPrice;
                decimal lineTotal = Math.Max(0, lineSub - item.DiscountAmount);
                subTotal += lineSub;
                itemDiscountTotal += item.DiscountAmount;

                saleItems.Add(new SaleItem
                {
                    ProductId = prod.Id,
                    ProductName = prod.Name,
                    CostPrice = prod.CostPrice,
                    Quantity = item.Quantity,
                    UnitPrice = item.UnitPrice,
                    SubTotal = lineSub,
                    DiscountAmount = item.DiscountAmount,
                    TotalAmount = lineTotal
                });
            }

            decimal totalDiscount = itemDiscountTotal + req.ExtraDiscount;
            decimal finalPayable = Math.Max(0, subTotal - totalDiscount);
            decimal dues = Math.Max(0, finalPayable - req.PaidAmount);
            decimal change = Math.Max(0, req.PaidAmount - finalPayable);

            var sale = new Sale
            {
                InvoiceNumber = invoiceNo,
                SaleDate = DateTime.UtcNow,
                CustomerId = customer?.Id ?? 1,
                CustomerType = customer?.Name ?? "Walk-in",
                MobileNumber = customer?.Phone,
                SubTotal = subTotal,
                DiscountAmount = totalDiscount,
                FinalPayable = finalPayable,
                GrandTotal = finalPayable,
                PaidAmount = req.PaidAmount,
                DuesAmount = dues,
                ChangeAmount = change,
                PaymentMethod = string.IsNullOrWhiteSpace(req.PaymentMethod) ? "Cash" : req.PaymentMethod,
                FundType = string.IsNullOrWhiteSpace(req.PaymentMethod) ? "Cash" : req.PaymentMethod,
                IsPosted = req.IsPosted,
                CashierId = userId,
                SaleItems = saleItems
            };

            _context.Sales.Add(sale);
            await _context.SaveChangesAsync();

            if (req.IsPosted)
            {
                await _inventoryService.DeductStockForSaleAsync(sale.Id, userId);
            }
            await _sequenceService.UpdateLastInvoiceNumberAsync(invoiceNo);

            return Ok(new
            {
                sale.Id,
                sale.InvoiceNumber,
                sale.FinalPayable,
                Message = $"Invoice {invoiceNo} saved successfully!"
            });
        }

        [HttpPut("api/sales/{id}")]
        public async Task<IActionResult> UpdateSale(int id, [FromBody] CreateMobileSaleRequest req)
        {
            var sale = await _context.Sales.Include(s => s.SaleItems).FirstOrDefaultAsync(s => s.Id == id);
            if (sale == null) return NotFound(new { message = "Invoice not found." });
            if (sale.IsPosted) return BadRequest(new { message = "Posted invoice cannot be edited." });
            if (req.Items == null || !req.Items.Any()) return BadRequest(new { message = "At least one item is required." });

            int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int userId);
            if (userId <= 0) userId = 1;

            if (req.IsPosted)
            {
                foreach (var item in req.Items)
                {
                    if (!await _inventoryService.HasSufficientStockAsync(item.ProductId, item.Quantity))
                    {
                        var prod = await _context.Products.FindAsync(item.ProductId);
                        return BadRequest(new { message = $"Insufficient stock for '{prod?.Name ?? "Product"}'." });
                    }
                }
            }

            _context.SaleItems.RemoveRange(sale.SaleItems);
            var customer = await _context.Customers.FindAsync(req.CustomerId);

            decimal subTotal = 0;
            decimal itemDiscountTotal = 0;
            var newItems = new List<SaleItem>();
            foreach (var item in req.Items)
            {
                var prod = await _context.Products.FindAsync(item.ProductId);
                if (prod == null) continue;
                decimal lineSub = item.Quantity * item.UnitPrice;
                decimal lineTotal = Math.Max(0, lineSub - item.DiscountAmount);
                subTotal += lineSub;
                itemDiscountTotal += item.DiscountAmount;
                newItems.Add(new SaleItem
                {
                    SaleId = sale.Id,
                    ProductId = prod.Id,
                    ProductName = prod.Name,
                    CostPrice = prod.CostPrice,
                    Quantity = item.Quantity,
                    UnitPrice = item.UnitPrice,
                    SubTotal = lineSub,
                    DiscountAmount = item.DiscountAmount,
                    TotalAmount = lineTotal
                });
            }

            decimal totalDiscount = itemDiscountTotal + req.ExtraDiscount;
            decimal finalPayable = Math.Max(0, subTotal - totalDiscount);

            sale.CustomerId = customer?.Id ?? sale.CustomerId;
            sale.CustomerType = customer?.Name ?? sale.CustomerType;
            sale.MobileNumber = customer?.Phone;
            sale.SubTotal = subTotal;
            sale.DiscountAmount = totalDiscount;
            sale.FinalPayable = finalPayable;
            sale.GrandTotal = finalPayable;
            sale.PaidAmount = req.PaidAmount;
            sale.DuesAmount = Math.Max(0, finalPayable - req.PaidAmount);
            sale.ChangeAmount = Math.Max(0, req.PaidAmount - finalPayable);
            sale.PaymentMethod = string.IsNullOrWhiteSpace(req.PaymentMethod) ? "Cash" : req.PaymentMethod;
            sale.FundType = sale.PaymentMethod;
            sale.IsPosted = req.IsPosted;
            sale.SaleItems = newItems;

            await _context.SaveChangesAsync();
            if (req.IsPosted)
            {
                await _inventoryService.DeductStockForSaleAsync(sale.Id, userId);
            }

            return Ok(new { sale.Id, sale.InvoiceNumber, Message = $"Invoice {sale.InvoiceNumber} updated!" });
        }

        [HttpPost("api/sales/{id}/post")]
        public async Task<IActionResult> PostSale(int id)
        {
            var sale = await _context.Sales.Include(s => s.SaleItems).FirstOrDefaultAsync(s => s.Id == id);
            if (sale == null) return NotFound(new { message = "Invoice not found." });
            if (sale.IsPosted) return BadRequest(new { message = "Already posted." });

            int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int userId);
            if (userId <= 0) userId = 1;

            foreach (var item in sale.SaleItems)
            {
                if (!await _inventoryService.HasSufficientStockAsync(item.ProductId, item.Quantity))
                    return BadRequest(new { message = $"Insufficient stock for '{item.ProductName}'." });
            }

            sale.IsPosted = true;
            await _context.SaveChangesAsync();
            await _inventoryService.DeductStockForSaleAsync(sale.Id, userId);
            return Ok(new { Message = $"Invoice {sale.InvoiceNumber} posted and stock deducted!" });
        }
    }
}
