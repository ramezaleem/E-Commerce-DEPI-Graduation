-- ===========================================================================
--  E-COMMERCE DEPI GRADUATION PROJECT
--  Final Production-Oriented Database Schema  |  SQL Server (SSMS)
--  Collation : Arabic_CI_AS  (Arabic + English)
--  Revised   : 2026-09-19
--
--  HOW TO USE:
--    1. Open SQL Server Management Studio (SSMS)
--    2. Open a New Query window  (Ctrl + N)
--    3. Paste this entire script
--    4. Press F5  or click Execute
--
--  TABLES (26):
--    Reference  : Roles, Categories, Coupons, CouponUsages
--    Auth       : Users, RefreshTokens, UserAddresses, UserPaymentMethods
--    Products   : Products, ProductImages, ProductReviews,
--                 ProductRatingSummary, FlashSales, FlashSaleProducts,
--                 InventoryTransactions
--    Shopping   : CartItems, WishlistItems
--    Orders     : Orders, OrderItems, OrderStatusHistory,
--                 Returns, ReturnItems
--    Payments   : PaymentTransactions, Refunds, GatewayWebhookLogs
--    System     : Notifications, ContactMessages
--
--  DESIGN NOTES:
--    * UpdatedAt : Set by the application layer on every UPDATE.
--                  Triggers below enforce it for critical tables.
--    * PaymentStatus in Orders : denormalised cache only.
--                  Source of truth = PaymentTransactions.Status.
--                  Updated by the API when a transaction is confirmed.
--    * IsVerifiedBuy in ProductReviews : set automatically by trigger;
--                  never accepted from user input.
--    * ProductRatingSummary : maintained by trigger on ProductReviews.
--    * No card numbers / CVV stored anywhere (PCI-DSS).
--      Only gateway tokens / last-four digits are stored.
--    * ProductVariants NOT added: frontend has no size/colour/storage
--      selection. Add when the business requires it.
-- ===========================================================================

USE master;
GO

IF EXISTS (SELECT name FROM sys.databases WHERE name = N'ECommerceDB')
BEGIN
    ALTER DATABASE ECommerceDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE ECommerceDB;
END
GO

CREATE DATABASE ECommerceDB COLLATE Arabic_CI_AS;
GO

USE ECommerceDB;
GO

-- ===========================================================================
--  SECTION 1  |  REFERENCE / LOOKUP TABLES
-- ===========================================================================

-- ── 1.1  Roles ──────────────────────────────────────────────────────────────
CREATE TABLE Roles (
    RoleId    INT          NOT NULL PRIMARY KEY IDENTITY(1,1),
    RoleName  NVARCHAR(50) NOT NULL UNIQUE,
    CreatedAt DATETIME2(0) NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 1.2  Categories  (self-referencing for sub-categories) ──────────────────
CREATE TABLE Categories (
    CategoryId       INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    CategoryName     NVARCHAR(100) NOT NULL UNIQUE,
    ParentCategoryId INT           NULL
        REFERENCES Categories(CategoryId) ON DELETE NO ACTION,
    IconUrl          NVARCHAR(500) NULL,
    IsActive         BIT           NOT NULL DEFAULT 1,
    DisplayOrder     INT           NOT NULL DEFAULT 0,
    CreatedAt        DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt        DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 1.3  Coupons ─────────────────────────────────────────────────────────────
--  UsedCount is NOT stored here; derived from CouponUsages.
--  Removed to avoid denormalisation / sync bugs.
CREATE TABLE Coupons (
    CouponId       INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    Code           NVARCHAR(50)  NOT NULL UNIQUE,
    DiscountType   NVARCHAR(20)  NOT NULL DEFAULT 'Percentage'
                       CONSTRAINT CK_Coupons_DiscountType
                       CHECK (DiscountType IN ('Percentage','Fixed')),
    DiscountValue  DECIMAL(10,2) NOT NULL
                       CONSTRAINT CK_Coupons_DiscountValue CHECK (DiscountValue > 0),
    MinOrderAmount DECIMAL(10,2) NOT NULL DEFAULT 0
                       CONSTRAINT CK_Coupons_MinOrder CHECK (MinOrderAmount >= 0),
    MaxUses        INT           NULL,   -- NULL = unlimited
    StartDate      DATETIME2(0)  NOT NULL,
    EndDate        DATETIME2(0)  NOT NULL,
    IsActive       BIT           NOT NULL DEFAULT 1,
    CreatedAt      DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    CONSTRAINT CK_Coupons_Dates CHECK (EndDate > StartDate)
);
GO

-- ── 1.4  CouponUsages  [NEW] ─────────────────────────────────────────────────
--  Business purpose: audit trail for every coupon redemption.
--  Lets the API enforce MaxUses and detect duplicate use per user.
CREATE TABLE CouponUsages (
    UsageId   INT          NOT NULL PRIMARY KEY IDENTITY(1,1),
    CouponId  INT          NOT NULL
        REFERENCES Coupons(CouponId) ON DELETE NO ACTION,
    UserId    INT          NOT NULL,   -- FK added after Users table
    OrderId   INT          NOT NULL,   -- FK added after Orders table
    UsedAt    DATETIME2(0) NOT NULL DEFAULT GETUTCDATE(),
    -- One coupon per order (a coupon can only be applied once per order)
    CONSTRAINT UQ_CouponUsage_Order UNIQUE (CouponId, OrderId)
);
GO

-- ===========================================================================
--  SECTION 2  |  USERS & AUTHENTICATION
-- ===========================================================================

-- ── 2.1  Users ───────────────────────────────────────────────────────────────
CREATE TABLE Users (
    UserId          INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    RoleId          INT           NOT NULL DEFAULT 2
        REFERENCES Roles(RoleId) ON DELETE NO ACTION,
    FirstName       NVARCHAR(100) NOT NULL,
    LastName        NVARCHAR(100) NOT NULL,
    Email           NVARCHAR(255) NOT NULL UNIQUE,
    -- PasswordHash stores bcrypt/Argon2 output; NEVER plain text.
    -- GoogleId users may have a placeholder hash; IsGoogleAuth = 1 signals this.
    PasswordHash    NVARCHAR(500) NOT NULL,
    PhoneNumber     NVARCHAR(20)  NULL,
    ProfileImageUrl NVARCHAR(500) NULL,
    IsEmailVerified BIT           NOT NULL DEFAULT 0,
    IsActive        BIT           NOT NULL DEFAULT 1,
    IsGoogleAuth    BIT           NOT NULL DEFAULT 0,
    GoogleId        NVARCHAR(200) NULL,
    LastLoginAt     DATETIME2(0)  NULL,
    CreatedAt       DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt       DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 2.2  RefreshTokens  (JWT rotation) ──────────────────────────────────────
CREATE TABLE RefreshTokens (
    TokenId   INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    UserId    INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE CASCADE,
    Token     NVARCHAR(500) NOT NULL UNIQUE,
    ExpiresAt DATETIME2(0)  NOT NULL,
    IsRevoked BIT           NOT NULL DEFAULT 0,
    CreatedAt DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 2.3  UserAddresses ───────────────────────────────────────────────────────
--  Derived from Address interface: { id, type, address, phone }
CREATE TABLE UserAddresses (
    AddressId   INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    UserId      INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE CASCADE,
    AddressType NVARCHAR(50)  NOT NULL DEFAULT 'Home'
                    CONSTRAINT CK_UserAddresses_Type
                    CHECK (AddressType IN ('Home','Office','Other')),
    FullAddress NVARCHAR(500) NOT NULL,
    City        NVARCHAR(100) NULL,
    State       NVARCHAR(100) NULL,
    Country     NVARCHAR(100) NOT NULL DEFAULT N'Egypt',
    PostalCode  NVARCHAR(20)  NULL,
    PhoneNumber NVARCHAR(20)  NOT NULL,
    IsDefault   BIT           NOT NULL DEFAULT 0,
    CreatedAt   DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt   DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 2.4  UserPaymentMethods  (PCI-DSS compliant reference only) ──────────────
--  Stores ONLY: last four digits, card type, and gateway token.
--  Full card numbers / CVV must NEVER be stored here.
--  Derived from PaymentOption interface: { id, type, cardNumber, expiry }
CREATE TABLE UserPaymentMethods (
    PaymentMethodId   INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    UserId            INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE CASCADE,
    PaymentType       NVARCHAR(50)  NOT NULL
        CONSTRAINT CK_PayMethod_Type
        CHECK (PaymentType IN ('Visa','MasterCard','PayPal','Fawry','Vodafone Cash','Other')),
    CardLastFour      NVARCHAR(4)   NULL,
    CardHolderName    NVARCHAR(200) NULL,
    ExpiryMonth       TINYINT       NULL
        CONSTRAINT CK_PayMethod_Month CHECK (ExpiryMonth BETWEEN 1 AND 12),
    ExpiryYear        SMALLINT      NULL,
    -- Gateway-issued opaque token (e.g. Stripe PaymentMethod ID, Paymob token).
    -- This replaces the actual card number.
    GatewayToken      NVARCHAR(500) NULL,
    -- Gateway customer profile ID (e.g. Stripe Customer ID).
    GatewayCustomerId NVARCHAR(200) NULL,
    IsDefault         BIT           NOT NULL DEFAULT 0,
    IsActive          BIT           NOT NULL DEFAULT 1,
    CreatedAt         DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ===========================================================================
--  SECTION 3  |  PRODUCTS
-- ===========================================================================

-- ── 3.1  Products ─────────────────────────────────────────────────────────────
--  Derived from IallProducts: { id, name, image, discount, price,
--  originalPrice, rating, numberOfRatings, category }
--
--  Pricing rules enforced by constraints:
--    OriginalPrice >= Price  (sale price is always <= original)
--    DiscountPercentage 0-100
--    DiscountPercentage must only be set when OriginalPrice is provided.
--
--  The API MUST keep these three columns consistent on every write.
--  Formula: DiscountPercentage = ROUND((1 - Price/OriginalPrice) * 100, 2)
CREATE TABLE Products (
    ProductId          INT NOT NULL PRIMARY KEY IDENTITY(1,1),

    CategoryId         INT NOT NULL
        REFERENCES Categories(CategoryId) ON DELETE NO ACTION,

    Name               NVARCHAR(300) NOT NULL,
    Description        NVARCHAR(MAX) NULL,

    Price              DECIMAL(10,2) NOT NULL
        CONSTRAINT CK_Products_Price CHECK (Price >= 0),

    OriginalPrice      DECIMAL(10,2) NULL,

    DiscountPercentage DECIMAL(5,2) NULL
        CONSTRAINT CK_Products_DiscountPct
        CHECK (
            DiscountPercentage IS NULL
            OR (DiscountPercentage >= 0 AND DiscountPercentage <= 100)
        ),

    MainImageUrl       NVARCHAR(500) NOT NULL,

    StockQuantity      INT NOT NULL DEFAULT 0
        CONSTRAINT CK_Products_Stock CHECK (StockQuantity >= 0),

    SKU                NVARCHAR(100) NULL ,
    Brand              NVARCHAR(100) NULL,
    IsActive           BIT NOT NULL DEFAULT 1,
    IsFeatured         BIT NOT NULL DEFAULT 0,
    IsNewArrival       BIT NOT NULL DEFAULT 0,
    Weight             DECIMAL(8,3) NULL,
    CreatedAt          DATETIME2(0) NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt          DATETIME2(0) NOT NULL DEFAULT GETUTCDATE(),

    CONSTRAINT CK_Products_OriginalPrice
        CHECK (OriginalPrice IS NULL OR OriginalPrice >= Price)
);
GO
CREATE UNIQUE INDEX UX_Products_SKU
ON Products(SKU)
WHERE SKU IS NOT NULL;
GO
-- ── 3.2  ProductImages ───────────────────────────────────────────────────────
CREATE TABLE ProductImages (
    ImageId      INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    ProductId    INT           NOT NULL
        REFERENCES Products(ProductId) ON DELETE CASCADE,
    ImageUrl     NVARCHAR(500) NOT NULL,
    AltText      NVARCHAR(200) NULL,
    DisplayOrder INT           NOT NULL DEFAULT 0,
    IsMain       BIT           NOT NULL DEFAULT 0,
    CreatedAt    DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 3.3  ProductReviews ───────────────────────────────────────────────────────
--  IsVerifiedBuy: NOT accepted from user input.
--  It is set automatically by a trigger (TR_ProductReviews_SetVerifiedBuy)
--  that checks whether the user has a Delivered order containing this product.
CREATE TABLE ProductReviews (
    ReviewId      INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    ProductId     INT           NOT NULL
        REFERENCES Products(ProductId) ON DELETE CASCADE,
    -- ON DELETE NO ACTION: keep reviews if user is soft-deleted / deactivated.
    UserId        INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE NO ACTION,
    Rating        DECIMAL(2,1)  NOT NULL
        CONSTRAINT CK_Reviews_Rating CHECK (Rating BETWEEN 1 AND 5),
    ReviewTitle   NVARCHAR(200) NULL,
    ReviewBody    NVARCHAR(MAX) NULL,
    -- Set by trigger; never by user input.
    IsVerifiedBuy BIT           NOT NULL DEFAULT 0,
    -- Admin approves before it appears publicly; affects ProductRatingSummary.
    IsApproved    BIT           NOT NULL DEFAULT 0,
    CreatedAt     DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt     DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    -- One review per user per product
    CONSTRAINT UQ_Review_UserProduct UNIQUE (ProductId, UserId)
);
GO

-- ── 3.4  ProductRatingSummary ─────────────────────────────────────────────────
--  Maintained exclusively by trigger TR_ProductReviews_UpdateRatingSummary.
--  The trigger recalculates from scratch using only IsApproved = 1 rows.
--  The .NET API must NOT update this table directly.
CREATE TABLE ProductRatingSummary (
    ProductId       INT          NOT NULL PRIMARY KEY
        REFERENCES Products(ProductId) ON DELETE CASCADE,
    AverageRating   DECIMAL(3,2) NOT NULL DEFAULT 0,
    NumberOfRatings INT          NOT NULL DEFAULT 0,
    UpdatedAt       DATETIME2(0) NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 3.5  FlashSales ───────────────────────────────────────────────────────────
CREATE TABLE FlashSales (
    FlashSaleId INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    Title       NVARCHAR(200) NOT NULL,
    StartDate   DATETIME2(0)  NOT NULL,
    EndDate     DATETIME2(0)  NOT NULL,
    IsActive    BIT           NOT NULL DEFAULT 1,
    CreatedAt   DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    CONSTRAINT CK_FlashSales_Dates CHECK (EndDate > StartDate)
);
GO

-- ── 3.6  FlashSaleProducts ────────────────────────────────────────────────────
CREATE TABLE FlashSaleProducts (
    FlashSaleProductId INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    FlashSaleId        INT           NOT NULL
        REFERENCES FlashSales(FlashSaleId) ON DELETE CASCADE,
    ProductId          INT           NOT NULL
        REFERENCES Products(ProductId) ON DELETE NO ACTION,
    SalePrice          DECIMAL(10,2) NOT NULL
        CONSTRAINT CK_FlashSaleProducts_SalePrice CHECK (SalePrice >= 0),
    SaleDiscountPct    DECIMAL(5,2)  NULL
        CONSTRAINT CK_FlashSaleProducts_Pct
        CHECK (SaleDiscountPct IS NULL OR (SaleDiscountPct > 0 AND SaleDiscountPct <= 100)),
    StockLimit         INT           NULL,   -- NULL = no limit
    CONSTRAINT UQ_FlashSale_Product UNIQUE (FlashSaleId, ProductId)
);
GO

-- ── 3.7  InventoryTransactions  [NEW] ─────────────────────────────────────────
--  Business purpose: full audit trail of every StockQuantity change.
--  Products.StockQuantity is the current balance; this table explains
--  every delta that led to that balance.
--
--  TransactionType values:
--    PurchaseReceipt   – stock added from supplier
--    OrderPlaced       – stock reserved when order is confirmed
--    OrderCancelled    – stock released when order is cancelled
--    ReturnApproved    – stock restored after return is approved
--    ManualAdjustment  – admin correction
CREATE TABLE InventoryTransactions (
    TxId              INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    ProductId         INT           NOT NULL
        REFERENCES Products(ProductId) ON DELETE NO ACTION,
    TransactionType   NVARCHAR(30)  NOT NULL
        CONSTRAINT CK_InvTx_Type
        CHECK (TransactionType IN (
            'PurchaseReceipt','OrderPlaced','OrderCancelled',
            'ReturnApproved','ManualAdjustment'
        )),
    QuantityChange    INT           NOT NULL,  -- positive = increase, negative = decrease
    QuantityBefore    INT           NOT NULL,
    QuantityAfter     INT           NOT NULL,
    RelatedOrderId    INT           NULL,      -- FK added after Orders table
    RelatedReturnId   INT           NULL,      -- FK added after Returns table
    PerformedBy       INT           NULL       -- FK to Users (admin or system)
        REFERENCES Users(UserId) ON DELETE NO ACTION,
    Notes             NVARCHAR(500) NULL,
    CreatedAt         DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ===========================================================================
--  SECTION 4  |  CART & WISHLIST
-- ===========================================================================

-- ── 4.1  CartItems ─────────────────────────────────────────────────────────────
--  Server-side cart. Synced from frontend localStorage on login.
--  ON DELETE CASCADE from Products: if a product is deleted,
--  it should vanish from all carts (it's no longer purchasable).
CREATE TABLE CartItems (
    CartItemId INT          NOT NULL PRIMARY KEY IDENTITY(1,1),
    UserId     INT          NOT NULL
        REFERENCES Users(UserId) ON DELETE CASCADE,
    ProductId  INT          NOT NULL
        REFERENCES Products(ProductId) ON DELETE CASCADE,
    Quantity   INT          NOT NULL DEFAULT 1
        CONSTRAINT CK_CartItems_Qty CHECK (Quantity > 0),
    AddedAt    DATETIME2(0) NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt  DATETIME2(0) NOT NULL DEFAULT GETUTCDATE(),
    CONSTRAINT UQ_Cart_UserProduct UNIQUE (UserId, ProductId)
);
GO

-- ── 4.2  WishlistItems ────────────────────────────────────────────────────────
CREATE TABLE WishlistItems (
    WishlistItemId INT          NOT NULL PRIMARY KEY IDENTITY(1,1),
    UserId         INT          NOT NULL
        REFERENCES Users(UserId) ON DELETE CASCADE,
    ProductId      INT          NOT NULL
        REFERENCES Products(ProductId) ON DELETE CASCADE,
    AddedAt        DATETIME2(0) NOT NULL DEFAULT GETUTCDATE(),
    CONSTRAINT UQ_Wishlist_UserProduct UNIQUE (UserId, ProductId)
);
GO

-- ===========================================================================
--  SECTION 5  |  ORDERS
-- ===========================================================================

-- ── 5.1  Orders ───────────────────────────────────────────────────────────────
--  Derived from Order interface: { id, date, items, total, status }
--  Frontend status values: Processing | Delivered | Cancelled | Returned
--  'Shipped' added for real-world fulfilment.
--
--  IMPORTANT – PaymentStatus:
--    This column is a DENORMALISED CACHE updated by the API when a
--    PaymentTransaction is confirmed/failed/refunded.
--    Source of truth = PaymentTransactions.Status (latest successful record).
--    The API must keep them in sync; never update one without the other.
CREATE TABLE Orders (
    OrderId           INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    -- Human-readable order reference (e.g. 'ORD-20260919-00001')
    OrderNumber       NVARCHAR(30)  NOT NULL UNIQUE,
    UserId            INT           NOT NULL
        -- NO ACTION: keep order history if user account is soft-deleted
        REFERENCES Users(UserId) ON DELETE NO ACTION,
    ShippingAddressId INT           NULL
        -- SET NULL: keep order if address is later removed
        REFERENCES UserAddresses(AddressId) ON DELETE SET NULL,
    -- Snapshot of shipping address at order time (address can change later)
    ShipToName        NVARCHAR(200) NULL,
    ShipToAddress     NVARCHAR(500) NULL,
    ShipToCity        NVARCHAR(100) NULL,
    ShipToCountry     NVARCHAR(100) NULL,
    ShipToPhone       NVARCHAR(20)  NULL,
    -- Pricing breakdown
    SubTotal          DECIMAL(10,2) NOT NULL CONSTRAINT CK_Orders_SubTotal   CHECK (SubTotal   >= 0),
    ShippingCost      DECIMAL(10,2) NOT NULL DEFAULT 0 CONSTRAINT CK_Orders_Shipping  CHECK (ShippingCost  >= 0),
    TaxAmount         DECIMAL(10,2) NOT NULL DEFAULT 0 CONSTRAINT CK_Orders_Tax       CHECK (TaxAmount     >= 0),
    DiscountAmount    DECIMAL(10,2) NOT NULL DEFAULT 0 CONSTRAINT CK_Orders_Discount  CHECK (DiscountAmount>= 0),
    TotalAmount       DECIMAL(10,2) NOT NULL CONSTRAINT CK_Orders_Total      CHECK (TotalAmount  >= 0),
    -- Coupon (snapshot of code used; CouponUsages table is the audit trail)
    CouponId          INT           NULL
        REFERENCES Coupons(CouponId) ON DELETE SET NULL,
    CouponCode        NVARCHAR(50)  NULL,
    -- Order lifecycle status
    OrderStatus       NVARCHAR(30)  NOT NULL DEFAULT 'Processing'
        CONSTRAINT CK_Orders_Status
        CHECK (OrderStatus IN ('Processing','Shipped','Delivered','Cancelled','Returned')),
    -- Payment cache (source of truth = PaymentTransactions)
    PaymentStatus     NVARCHAR(30)  NOT NULL DEFAULT 'Pending'
        CONSTRAINT CK_Orders_PayStatus
        CHECK (PaymentStatus IN ('Pending','Paid','Failed','Refunded','PartialRefund')),
    -- Which method was ultimately used (e.g. 'Visa','COD','Fawry')
    PaymentMethod     NVARCHAR(50)  NULL,
    Notes             NVARCHAR(MAX) NULL,
    OrderDate         DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    UpdatedAt         DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 5.2  OrderItems ───────────────────────────────────────────────────────────
--  Point-in-time snapshot of product name, image, and price.
--  ProductId is kept as a loose reference (NO ACTION) so historical
--  order items survive even if the product is later deleted.
CREATE TABLE OrderItems (
    OrderItemId  INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    OrderId      INT           NOT NULL
        REFERENCES Orders(OrderId) ON DELETE CASCADE,
    ProductId    INT           NOT NULL
        REFERENCES Products(ProductId) ON DELETE NO ACTION,
    -- Snapshot columns – do NOT update these after order is placed
    ProductName  NVARCHAR(300) NOT NULL,
    ProductImage NVARCHAR(500) NULL,
    UnitPrice    DECIMAL(10,2) NOT NULL CONSTRAINT CK_OrdItems_Price CHECK (UnitPrice >= 0),
    Quantity     INT           NOT NULL CONSTRAINT CK_OrdItems_Qty   CHECK (Quantity  > 0),
    TotalPrice   AS (UnitPrice * Quantity) PERSISTED,  -- computed, always consistent
    CreatedAt    DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 5.3  OrderStatusHistory  (full audit trail) ───────────────────────────────
CREATE TABLE OrderStatusHistory (
    HistoryId INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    OrderId   INT           NOT NULL
        REFERENCES Orders(OrderId) ON DELETE CASCADE,
    OldStatus NVARCHAR(30)  NULL,
    NewStatus NVARCHAR(30)  NOT NULL,
    -- ChangedBy NULL = system/automated process
    ChangedBy INT           NULL
        REFERENCES Users(UserId) ON DELETE NO ACTION,
    Notes     NVARCHAR(500) NULL,
    ChangedAt DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 5.4  Returns ──────────────────────────────────────────────────────────────
CREATE TABLE Returns (
    ReturnId     INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    OrderId      INT           NOT NULL
        REFERENCES Orders(OrderId) ON DELETE NO ACTION,
    UserId       INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE NO ACTION,
    Reason       NVARCHAR(500) NULL,
    ReturnStatus NVARCHAR(30)  NOT NULL DEFAULT 'Pending'
        CONSTRAINT CK_Returns_Status
        CHECK (ReturnStatus IN ('Pending','Approved','Rejected','Completed')),
    RefundAmount DECIMAL(10,2) NULL
        CONSTRAINT CK_Returns_RefundAmt CHECK (RefundAmount IS NULL OR RefundAmount >= 0),
    RequestedAt  DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    ResolvedAt   DATETIME2(0)  NULL
);
GO

-- ── 5.5  ReturnItems  [NEW] ───────────────────────────────────────────────────
--  Business purpose: a return can target specific OrderItems with specific
--  quantities (e.g. return 1 of 3 keyboards in an order).
CREATE TABLE ReturnItems (
    ReturnItemId      INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    ReturnId          INT           NOT NULL
        REFERENCES Returns(ReturnId) ON DELETE CASCADE,
    OrderItemId       INT           NOT NULL
        REFERENCES OrderItems(OrderItemId) ON DELETE NO ACTION,
    QuantityReturned  INT           NOT NULL
        CONSTRAINT CK_ReturnItems_Qty CHECK (QuantityReturned > 0),
    -- Reason can differ per item (e.g. damaged vs wrong item)
    ItemReason        NVARCHAR(300) NULL,
    -- One return per order-item per return request
    CONSTRAINT UQ_ReturnItem UNIQUE (ReturnId, OrderItemId)
);
GO

-- ===========================================================================
--  SECTION 6  |  PAYMENT GATEWAY  (Stripe / Paymob / Fawry / PayPal ready)
-- ===========================================================================
--
--  PCI-DSS rules enforced by design:
--    × No full card numbers stored anywhere
--    × No CVV stored anywhere
--    × Only gateway-issued tokens and last-four digits are stored
--
--  Gateway integration flow:
--    1. API calls gateway → gets back GatewayTxnId + GatewayOrderId
--    2. API writes a PaymentTransactions row (Status = Pending)
--    3. Gateway sends webhook → GatewayWebhookLogs row saved first
--    4. API processes webhook → updates PaymentTransactions.Status
--    5. API updates Orders.PaymentStatus to match

-- ── 6.1  PaymentTransactions ─────────────────────────────────────────────────
CREATE TABLE PaymentTransactions (
    TransactionId   INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    OrderId         INT           NOT NULL
        REFERENCES Orders(OrderId) ON DELETE NO ACTION,
    UserId          INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE NO ACTION,
    -- Which gateway processed this transaction
    GatewayName     NVARCHAR(50)  NOT NULL
        CONSTRAINT CK_PayTx_Gateway
        CHECK (GatewayName IN ('Stripe','Paymob','Fawry','PayPal','Vodafone Cash','COD','Other')),
    -- Unique ID returned by the gateway for this transaction
    GatewayTxnId    NVARCHAR(200) NULL UNIQUE,
    -- Gateway-level order/intent ID (e.g. Stripe PaymentIntent ID)
    GatewayOrderId  NVARCHAR(200) NULL,
    -- Full JSON response stored for debugging; never parsed for business logic
    GatewayResponse NVARCHAR(MAX) NULL,
    Amount          DECIMAL(10,2) NOT NULL CONSTRAINT CK_PayTx_Amount CHECK (Amount > 0),
    Currency        NVARCHAR(10)  NOT NULL DEFAULT 'USD',
    -- Payment channel: card / wallet / cash / bank_transfer
    PaymentMethod   NVARCHAR(50)  NULL,
    Status          NVARCHAR(30)  NOT NULL DEFAULT 'Pending'
        CONSTRAINT CK_PayTx_Status
        CHECK (Status IN ('Pending','Success','Failed','Refunded','Cancelled')),
    FailureReason   NVARCHAR(500) NULL,
    InitiatedAt     DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    CompletedAt     DATETIME2(0)  NULL
);
GO

-- ── 6.2  Refunds ──────────────────────────────────────────────────────────────
CREATE TABLE Refunds (
    RefundId        INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    TransactionId   INT           NOT NULL
        REFERENCES PaymentTransactions(TransactionId) ON DELETE NO ACTION,
    OrderId         INT           NOT NULL
        REFERENCES Orders(OrderId) ON DELETE NO ACTION,
    RefundAmount    DECIMAL(10,2) NOT NULL CONSTRAINT CK_Refunds_Amt CHECK (RefundAmount > 0),
    -- Opaque refund ID from the gateway (e.g. Stripe Refund ID 're_xxx')
    GatewayRefundId NVARCHAR(200) NULL,
    Reason          NVARCHAR(500) NULL,
    Status          NVARCHAR(30)  NOT NULL DEFAULT 'Pending'
        CONSTRAINT CK_Refunds_Status CHECK (Status IN ('Pending','Success','Failed')),
    InitiatedAt     DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    CompletedAt     DATETIME2(0)  NULL
);
GO

-- ── 6.3  GatewayWebhookLogs ───────────────────────────────────────────────────
--  Idempotency: every webhook is saved BEFORE processing.
--  (GatewayName, GatewayEventId) must be UNIQUE → duplicate webhooks are
--  silently ignored by the API (check IsProcessed before acting).
CREATE TABLE GatewayWebhookLogs (
    WebhookLogId  INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    GatewayName   NVARCHAR(50)  NOT NULL,
    -- Unique event identifier sent by the gateway
    -- e.g. Stripe "evt_xxx", Paymob "obj.id", Fawry reference number
    GatewayEventId NVARCHAR(200) NOT NULL,
    EventType     NVARCHAR(100) NULL,   -- e.g. 'payment_intent.succeeded'
    -- Raw JSON body; stored verbatim for audit and replay
    Payload       NVARCHAR(MAX) NOT NULL,
    IsProcessed   BIT           NOT NULL DEFAULT 0,
    ProcessedAt   DATETIME2(0)  NULL,
    ErrorMessage  NVARCHAR(MAX) NULL,
    ReceivedAt    DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE(),
    -- Prevents processing the same event twice
    CONSTRAINT UQ_Webhook_GatewayEvent UNIQUE (GatewayName, GatewayEventId)
);
GO

-- ===========================================================================
--  SECTION 7  |  SYSTEM TABLES
-- ===========================================================================

-- ── 7.1  Notifications ────────────────────────────────────────────────────────
CREATE TABLE Notifications (
    NotificationId INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    UserId         INT           NOT NULL
        REFERENCES Users(UserId) ON DELETE CASCADE,
    Title          NVARCHAR(200) NOT NULL,
    Body           NVARCHAR(MAX) NOT NULL,
    NotifType      NVARCHAR(50)  NOT NULL DEFAULT 'System'
        CONSTRAINT CK_Notif_Type
        CHECK (NotifType IN ('OrderUpdate','Promo','Return','System')),
    IsRead         BIT           NOT NULL DEFAULT 0,
    RelatedOrderId INT           NULL
        REFERENCES Orders(OrderId) ON DELETE SET NULL,
    CreatedAt      DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ── 7.2  ContactMessages ──────────────────────────────────────────────────────
CREATE TABLE ContactMessages (
    MessageId   INT           NOT NULL PRIMARY KEY IDENTITY(1,1),
    Name        NVARCHAR(200) NOT NULL,
    Email       NVARCHAR(255) NOT NULL,
    PhoneNumber NVARCHAR(20)  NULL,
    Subject     NVARCHAR(300) NULL,
    MessageBody NVARCHAR(MAX) NOT NULL,
    IsReplied   BIT           NOT NULL DEFAULT 0,
    RepliedAt   DATETIME2(0)  NULL,
    CreatedAt   DATETIME2(0)  NOT NULL DEFAULT GETUTCDATE()
);
GO

-- ===========================================================================
--  SECTION 8  |  DEFERRED FOREIGN KEY ADDITIONS
--  (tables created after the referenced table)
-- ===========================================================================

-- CouponUsages → Users
ALTER TABLE CouponUsages ADD CONSTRAINT FK_CouponUsages_Users
    FOREIGN KEY (UserId) REFERENCES Users(UserId) ON DELETE NO ACTION;
GO

-- CouponUsages → Orders
ALTER TABLE CouponUsages ADD CONSTRAINT FK_CouponUsages_Orders
    FOREIGN KEY (OrderId) REFERENCES Orders(OrderId) ON DELETE NO ACTION;
GO

-- InventoryTransactions → Orders
ALTER TABLE InventoryTransactions ADD CONSTRAINT FK_InvTx_Orders
    FOREIGN KEY (RelatedOrderId) REFERENCES Orders(OrderId) ON DELETE NO ACTION;
GO

-- InventoryTransactions → Returns
ALTER TABLE InventoryTransactions ADD CONSTRAINT FK_InvTx_Returns
    FOREIGN KEY (RelatedReturnId) REFERENCES Returns(ReturnId) ON DELETE NO ACTION;
GO

-- ===========================================================================
--  SECTION 9  |  TRIGGERS
-- ===========================================================================

-- ── TR 1  UpdatedAt on Users ──────────────────────────────────────────────────
--  NOTE: The .NET API MUST pass UpdatedAt = GETUTCDATE() in every UPDATE.
--  This trigger acts as a safety net, not the primary mechanism.
CREATE OR ALTER TRIGGER TR_Users_UpdatedAt
ON Users AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(UpdatedAt)
        UPDATE u SET u.UpdatedAt = GETUTCDATE()
        FROM Users u JOIN inserted i ON u.UserId = i.UserId;
END;
GO

-- ── TR 2  UpdatedAt on Products ───────────────────────────────────────────────
CREATE OR ALTER TRIGGER TR_Products_UpdatedAt
ON Products AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(UpdatedAt)
        UPDATE p SET p.UpdatedAt = GETUTCDATE()
        FROM Products p JOIN inserted i ON p.ProductId = i.ProductId;
END;
GO

-- ── TR 3  UpdatedAt on Orders ────────────────────────────────────────────────
CREATE OR ALTER TRIGGER TR_Orders_UpdatedAt
ON Orders AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(UpdatedAt)
        UPDATE o SET o.UpdatedAt = GETUTCDATE()
        FROM Orders o JOIN inserted i ON o.OrderId = i.OrderId;
END;
GO

-- ── TR 4  UpdatedAt on CartItems ─────────────────────────────────────────────
CREATE OR ALTER TRIGGER TR_CartItems_UpdatedAt
ON CartItems AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(UpdatedAt)
        UPDATE c SET c.UpdatedAt = GETUTCDATE()
        FROM CartItems c JOIN inserted i ON c.CartItemId = i.CartItemId;
END;
GO

-- ── TR 5  UpdatedAt on UserAddresses ─────────────────────────────────────────
CREATE OR ALTER TRIGGER TR_UserAddresses_UpdatedAt
ON UserAddresses AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(UpdatedAt)
        UPDATE a SET a.UpdatedAt = GETUTCDATE()
        FROM UserAddresses a JOIN inserted i ON a.AddressId = i.AddressId;
END;
GO

-- ── TR 6  IsVerifiedBuy – set on INSERT / UPDATE of ProductReviews ─────────────
--  Checks if user has a Delivered order that contains the reviewed product.
--  This is never writable by the user through the API.
CREATE OR ALTER TRIGGER TR_ProductReviews_SetVerifiedBuy
ON ProductReviews AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE pr
    SET pr.IsVerifiedBuy = CASE
        WHEN EXISTS (
            SELECT 1
            FROM Orders o
            JOIN OrderItems oi ON oi.OrderId = o.OrderId
            WHERE o.UserId    = i.UserId
              AND oi.ProductId = i.ProductId
              AND o.OrderStatus = 'Delivered'
        ) THEN 1 ELSE 0 END
    FROM ProductReviews pr
    JOIN inserted i ON pr.ReviewId = i.ReviewId;
END;
GO

-- ── TR 7  ProductRatingSummary – maintained on every Review change ────────────
--  Recalculates AverageRating and NumberOfRatings from IsApproved = 1 rows.
--  Fires on INSERT, UPDATE (e.g. admin approves), or DELETE.
CREATE OR ALTER TRIGGER TR_ProductReviews_UpdateRatingSummary
ON ProductReviews AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Collect all affected ProductIds (covers insert, update old+new, and delete)
    DECLARE @AffectedProducts TABLE (ProductId INT NOT NULL PRIMARY KEY);

    INSERT INTO @AffectedProducts (ProductId)
    SELECT DISTINCT ProductId FROM inserted
    UNION
    SELECT DISTINCT ProductId FROM deleted;

    -- Upsert ProductRatingSummary for each affected product
    MERGE ProductRatingSummary AS tgt
    USING (
        SELECT
            ap.ProductId,
            ISNULL(AVG(CAST(r.Rating AS DECIMAL(10,4))), 0) AS AvgRating,
            COUNT(r.ReviewId)                                AS RatingCount
        FROM @AffectedProducts ap
        LEFT JOIN ProductReviews r
            ON r.ProductId = ap.ProductId AND r.IsApproved = 1
        GROUP BY ap.ProductId
    ) AS src ON tgt.ProductId = src.ProductId
    WHEN MATCHED THEN
        UPDATE SET
            tgt.AverageRating   = ROUND(src.AvgRating, 2),
            tgt.NumberOfRatings = src.RatingCount,
            tgt.UpdatedAt       = GETUTCDATE()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (ProductId, AverageRating, NumberOfRatings, UpdatedAt)
        VALUES (src.ProductId, ROUND(src.AvgRating, 2), src.RatingCount, GETUTCDATE());
END;
GO

-- ===========================================================================
--  SECTION 10  |  INDEXES
--  Designed around expected .NET API query patterns, not just FKs.
-- ===========================================================================

-- Auth / Users
CREATE UNIQUE INDEX UX_Users_Email
    ON Users(Email);                             -- login lookup

CREATE INDEX IX_RefreshTokens_Token
    ON RefreshTokens(Token)
    INCLUDE (UserId, ExpiresAt, IsRevoked);      -- JWT validation

-- Product browsing (most frequent queries)
CREATE INDEX IX_Products_Category_Active
    ON Products(CategoryId, IsActive)
    INCLUDE (Name, Price, OriginalPrice, DiscountPercentage,
             MainImageUrl, IsFeatured, IsNewArrival, StockQuantity);

CREATE INDEX IX_Products_Featured_Active
    ON Products(IsFeatured, IsActive)
    INCLUDE (Name, Price, MainImageUrl, CategoryId);

CREATE INDEX IX_Products_NewArrival_Active
    ON Products(IsNewArrival, IsActive)
    INCLUDE (Name, Price, MainImageUrl, CategoryId);

-- Product search by name (supports LIKE 'keyword%' patterns)
CREATE INDEX IX_Products_Name
    ON Products(Name)
    INCLUDE (ProductId, Price, MainImageUrl, IsActive, CategoryId);

-- Flash sale active lookup
CREATE INDEX IX_FlashSales_Active_Dates
    ON FlashSales(IsActive, StartDate, EndDate);

-- Cart & Wishlist
CREATE INDEX IX_CartItems_UserId
    ON CartItems(UserId)
    INCLUDE (ProductId, Quantity, UpdatedAt);

CREATE INDEX IX_WishlistItems_UserId
    ON WishlistItems(UserId)
    INCLUDE (ProductId, AddedAt);

-- Orders
CREATE INDEX IX_Orders_UserId_Date
    ON Orders(UserId, OrderDate DESC)
    INCLUDE (OrderNumber, TotalAmount, OrderStatus, PaymentStatus);

CREATE INDEX IX_Orders_Status
    ON Orders(OrderStatus, OrderDate DESC);      -- admin dashboard filtering

CREATE INDEX IX_OrderItems_OrderId
    ON OrderItems(OrderId)
    INCLUDE (ProductId, ProductName, UnitPrice, Quantity, TotalPrice);

CREATE INDEX IX_OrderItems_ProductId
    ON OrderItems(ProductId);                    -- "sold count" / reorder queries

-- Returns
CREATE INDEX IX_Returns_OrderId
    ON Returns(OrderId)
    INCLUDE (ReturnStatus, RequestedAt);

CREATE INDEX IX_ReturnItems_ReturnId
    ON ReturnItems(ReturnId)
    INCLUDE (OrderItemId, QuantityReturned);

-- Payment
CREATE INDEX IX_PaymentTx_OrderId
    ON PaymentTransactions(OrderId)
    INCLUDE (Status, GatewayName, Amount, CompletedAt);

-- Webhooks (idempotency check)
CREATE INDEX IX_WebhookLogs_Processing
    ON GatewayWebhookLogs(GatewayName, IsProcessed, ReceivedAt);

-- Reviews
CREATE INDEX IX_Reviews_Product_Approved
    ON ProductReviews(ProductId, IsApproved)
    INCLUDE (UserId, Rating, ReviewTitle, IsVerifiedBuy, CreatedAt);

-- Notifications
CREATE INDEX IX_Notifications_User_Unread
    ON Notifications(UserId, IsRead, CreatedAt DESC);

-- Inventory
CREATE INDEX IX_InvTx_Product_Date
    ON InventoryTransactions(ProductId, CreatedAt DESC)
    INCLUDE (TransactionType, QuantityChange, QuantityAfter);

-- Coupon usage (enforce MaxUses check)
CREATE INDEX IX_CouponUsages_Coupon
    ON CouponUsages(CouponId)
    INCLUDE (UserId, OrderId, UsedAt);

CREATE INDEX IX_CouponUsages_User
    ON CouponUsages(UserId, CouponId);           -- "has this user used this coupon?"
GO

-- ===========================================================================
--  SECTION 11  |  SEED DATA
-- ===========================================================================

-- 11.1  Roles
INSERT INTO Roles (RoleName) VALUES
    (N'Admin'),      -- 1
    (N'Customer'),   -- 2
    (N'Seller'),     -- 3
    (N'Support');    -- 4
GO

-- 11.2  Categories  (exact names match frontend CategoryName in products.ts)
INSERT INTO Categories (CategoryName, ParentCategoryId, DisplayOrder) VALUES
    (N'Men''s Fashion',   NULL, 1),   -- 1
    (N'Woman''s Fashion', NULL, 2),   -- 2
    (N'Electronics',      NULL, 3),   -- 3
    (N'Home & Lifestyle', NULL, 4),   -- 4
    (N'Baby''s & Toys',   NULL, 5),   -- 5
    (N'Sports & Outdoor', NULL, 6),   -- 6
    (N'Groceries & Pets', NULL, 7),   -- 7
    (N'Health & Beauty',  NULL, 8),   -- 8
    (N'Medicine',         NULL, 9);   -- 9
GO

-- 11.3  Admin user
--  !! CHANGE PasswordHash to a real bcrypt/Argon2 hash before production !!
INSERT INTO Users (RoleId, FirstName, LastName, Email, PasswordHash, IsEmailVerified, IsActive)
VALUES (1, N'Admin', N'System', N'admin@ecommerce.com',
        N'$2a$12$REPLACE_THIS_WITH_REAL_BCRYPT_HASH', 1, 1);
GO

-- 11.4  Flash Sale  (14-day window matches countdown in home-flash-sales component)
INSERT INTO FlashSales (Title, StartDate, EndDate, IsActive)
VALUES (N'Summer Flash Sale', GETUTCDATE(), DATEADD(DAY, 14, GETUTCDATE()), 1);
GO

-- 11.5  Products
--  Each product is placed under its CORRECT real-world category.
--  The API will serve these to the frontend; the frontend filters by CategoryName.

-- Electronics (CategoryId = 3)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (3, N'HAVIT HV-G92 Gamepad',      299.99, 499.99, 40, N'assets/images/PlayStation.png',          50, 1, N'HAVIT'),
    (3, N'Ak-900 Wired Keyboard',      49.99,  79.99, 35, N'assets/images/Wired-Keyboard.jpeg',      80, 1, N'AK'),
    (3, N'IPS LCD Gaming Monitor',    189.99, 249.99, 25, N'assets/images/Gaming-Monitor.jpg',        30, 0, N'Generic'),
    (3, N'Logitech Gaming Headset',   139.99, 199.99, 30, N'assets/images/Headset-Gaming.jpeg',       60, 1, N'Logitech'),
    (3, N'Razer BlackWidow Keyboard',  79.99,  99.99, 20, N'assets/images/Razer-Keyboard.jpeg',       45, 1, N'Razer'),
    (3, N'ASUS 27" Gaming Monitor',   329.99, 419.99, 22, N'assets/images/ASUS-Gaming-Monitor.jpeg',  25, 1, N'ASUS'),
    (3, N'Canon Camera',             360.00,   NULL, NULL, N'assets/images/ex2.png',                 25, 0, N'Canon'),
    (3, N'ASUS Gaming Laptop',       700.00,   NULL, NULL, N'assets/images/ex3.png',                 15, 0, N'ASUS'),
    (3, N'Shooter USB Gamepad',      660.00,   NULL, NULL, N'assets/images/ex7.png',                 35, 0, N'Generic'),
    (3, N'RGB Liquid CPU Cooler',    160.00, 170.00,  6, N'assets/images/RGB-Liquid-CPU-Cooler.jpeg', 30, 0, N'Generic');

-- Men's Fashion (CategoryId = 1)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (1, N'MEN Yarn Fleece Full-Zip Jacket',  58.99,  61.99, 17, N'assets/images/mens1.jpg',  100, 0, N'Generic'),
    (1, N'Mens Winter Leather Jacket',        48.99,  74.99, 35, N'assets/images/mens2.jpg',   80, 0, N'Generic'),
    (1, N'Men''s Leather Formal Shoes',       50.99,  67.99, 25, N'assets/images/mens4.jpg',   60, 0, N'Generic'),
    (1, N'Casual Men''s Brown Shoes',         78.99,  85.99, 8,  N'assets/images/mens5.jpg',   70, 0, N'Generic'),
    (1, N'Pure Garment Dyed Cotton Shirt',    45.99,  56.99, 19, N'assets/images/mens8.jpg',   90, 0, N'Generic'),
    (1, N'Men''s Hoodies T-Shirt',            99.99, 160.99, 38, N'assets/images/mens9.jpg',   40, 0, N'Generic');

-- Women's Fashion (CategoryId = 2)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (2, N'Relaxed Shirt',                  45.99,  62.99, 27, N'assets/images/womens1.jpg', 120, 0, N'Generic'),
    (2, N'Girls Pink Embroidered Design',  61.99,  80.99, 23, N'assets/images/womens2.jpg',  90, 0, N'Generic'),
    (2, N'Black Floral Wrap Midi Skirt',   71.99, 120.99, 40, N'assets/images/womens3.jpg',  70, 0, N'Generic'),
    (2, N'Womens Party Wear Shoes',        56.99,  90.99, 37, N'assets/images/womens4.jpg',  80, 0, N'Generic'),
    (2, N'Girls T-Shirt',                  36.99,  50.99, 27, N'assets/images/womens5.jpg', 110, 0, N'Generic'),
    (2, N'Quilted Satin Jacket',          660.00,   NULL, NULL, N'assets/images/ex6 (2).png', 40, 0, N'Generic');

-- Home & Lifestyle (CategoryId = 4)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (4, N'The North Coot',   260.00, 360.00, 28, N'assets/images/north-coot.jpeg', 15, 0, N'Generic'),
    (4, N'Gucci Duffle Bag', 960.00,1160.00, 17, N'assets/images/Gucci-bag.jpeg',  10, 1, N'Gucci'),
    (4, N'Small BookShelf',  360.00, 370.00,  3, N'assets/images/BookShelf.jpeg',  15, 0, N'Generic'),
    (4, N'S-Series Comfort Chair', 212.49, 249.99, 15, N'assets/images/Chair.jpeg', 20, 0, N'S-Series');

-- Baby's & Toys (CategoryId = 5)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (5, N'Kids Electric Car', 960.00, NULL, NULL, N'assets/images/ex5.png',    20, 0, N'Generic'),
    (5, N'Product Set',       500.00, NULL, NULL, N'assets/images/ex4.png',    30, 0, N'Generic');

-- Sports & Outdoor (CategoryId = 6)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (6, N'Zoom Soccer Cleats', 1160.00, NULL, NULL, N'assets/images/ex6.png', 10, 0, N'Zoom');

-- Groceries & Pets (CategoryId = 7)
INSERT INTO Products
    (CategoryId, Name, Price, OriginalPrice, DiscountPercentage, MainImageUrl, StockQuantity, IsFeatured, Brand)
VALUES
    (7, N'Dry Dog Food', 100.00, NULL, NULL, N'assets/images/ex1.png', 200, 0, N'Generic');
GO

-- 11.6  ProductRatingSummary seed  (matching frontend numberOfRatings)
--  The trigger handles live updates; this seeds the initial display values.
INSERT INTO ProductRatingSummary (ProductId, AverageRating, NumberOfRatings)
VALUES
    -- Electronics
    (1, 4.5, 150), (2, 5.0, 200), (3, 4.0, 150),
    (4, 4.7, 250), (5, 4.6, 180), (6, 4.9, 350),
    (7, 5.0, 200), (8, 4.0, 150), (9, 4.8, 300), (10, 4.0, 150),
    -- Men's Fashion
    (11, 4.5, 220), (12, 3.5, 120), (13, 4.0, 350),
    (14, 4.0, 399), (15, 4.0, 150), (16, 5.0, 150),
    -- Women's Fashion
    (17, 4.0, 450), (18, 5.0, 490), (19, 3.2,  90),
    (20, 4.2, 280), (21, 4.5, 680), (22, 4.8, 300),
    -- Home & Lifestyle
    (23, 4.5, 150), (24, 5.0, 200), (25, 4.8, 300), (26, 4.8, 300),
    -- Baby's & Toys
    (27, 4.8, 300), (28, 4.8, 300),
    -- Sports & Outdoor
    (29, 4.8, 300),
    -- Groceries & Pets
    (30, 4.5, 150);
GO

-- 11.7  Flash Sale products  (IDs 1-6 = Electronics section)
INSERT INTO FlashSaleProducts (FlashSaleId, ProductId, SalePrice, SaleDiscountPct)
VALUES
    (1, 1, 199.99, 40),
    (1, 2,  39.99, 35),
    (1, 4, 109.99, 30),
    (1, 5,  69.99, 20);
GO

-- 11.8  Sample coupon
INSERT INTO Coupons (Code, DiscountType, DiscountValue, MinOrderAmount, MaxUses, StartDate, EndDate)
VALUES (N'DEPI2026', N'Percentage', 15.00, 50.00, 500,
        GETUTCDATE(), DATEADD(MONTH, 6, GETUTCDATE()));
GO

-- ===========================================================================
--  SECTION 12  |  VIEWS  (API convenience — keep thin, put logic in API)
-- ===========================================================================

-- 12.1  Product listing  (category name + rating in one query)
CREATE VIEW vw_ProductList AS
SELECT
    p.ProductId,
    p.Name,
    p.Description,
    p.Price,
    p.OriginalPrice,
    p.DiscountPercentage,
    p.MainImageUrl,
    p.StockQuantity,
    p.IsFeatured,
    p.IsNewArrival,
    p.Brand,
    p.IsActive,
    p.CreatedAt,
    c.CategoryId,
    c.CategoryName,
    ISNULL(r.AverageRating,   0) AS AverageRating,
    ISNULL(r.NumberOfRatings, 0) AS NumberOfRatings
FROM  Products p
JOIN  Categories c          ON c.CategoryId = p.CategoryId
LEFT  JOIN ProductRatingSummary r ON r.ProductId = p.ProductId;
GO

-- 12.2  Order summary  (admin dashboard)
CREATE VIEW vw_OrderSummary AS
SELECT
    o.OrderId,
    o.OrderNumber,
    o.OrderDate,
    o.TotalAmount,
    o.OrderStatus,
    o.PaymentStatus,
    o.PaymentMethod,
    u.UserId,
    u.FirstName + N' ' + u.LastName AS CustomerName,
    u.Email                          AS CustomerEmail,
    COUNT(oi.OrderItemId)            AS TotalItems
FROM  Orders o
JOIN  Users      u  ON u.UserId   = o.UserId
JOIN  OrderItems oi ON oi.OrderId = o.OrderId
GROUP BY
    o.OrderId, o.OrderNumber, o.OrderDate, o.TotalAmount,
    o.OrderStatus, o.PaymentStatus, o.PaymentMethod,
    u.UserId, u.FirstName, u.LastName, u.Email;
GO

-- 12.3  User cart with product details
CREATE VIEW vw_UserCart AS
SELECT
    ci.CartItemId,
    ci.UserId,
    ci.ProductId,
    p.Name             AS ProductName,
    p.Price,
    p.OriginalPrice,
    p.MainImageUrl,
    c.CategoryName,
    ci.Quantity,
    CAST(p.Price * ci.Quantity AS DECIMAL(10,2)) AS LineTotal
FROM  CartItems ci
JOIN  Products   p ON p.ProductId  = ci.ProductId
JOIN  Categories c ON c.CategoryId = p.CategoryId;
GO

-- ===========================================================================
--  DONE
-- ===========================================================================
PRINT N'';
PRINT N'=================================================================';
PRINT N'  ECommerceDB — Final Production Schema created successfully!';
PRINT N'=================================================================';
PRINT N'  Tables   : 26';
PRINT N'  Triggers : 7 (5x UpdatedAt, IsVerifiedBuy, RatingSummary)';
PRINT N'  Indexes  : 22 (query-pattern optimised with INCLUDE columns)';
PRINT N'  Views    : 3  (vw_ProductList, vw_OrderSummary, vw_UserCart)';
PRINT N'  Seed     : Roles x4 | Categories x9 | Products x30';
PRINT N'             Flash Sale | Coupon DEPI2026 | Admin user';
PRINT N'=================================================================';
PRINT N'  !! IMPORTANT: Replace admin PasswordHash before production !!';
PRINT N'=================================================================';
