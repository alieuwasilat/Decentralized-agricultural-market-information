;; Price Data Aggregator Smart Contract
;; Collects price data from markets, verifies accuracy, distributes to farmers,
;; calculates best prices, and coordinates direct sales

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-price (err u104))
(define-constant err-not-market (err u105))
(define-constant err-not-farmer (err u106))
(define-constant err-listing-not-active (err u107))

;; Data Variables
(define-data-var market-count uint u0)
(define-data-var farmer-count uint u0)
(define-data-var buyer-count uint u0)
(define-data-var price-report-count uint u0)
(define-data-var listing-count uint u0)
(define-data-var sale-count uint u0)

;; Data Maps
(define-map markets
  principal
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    registered-at: uint,
    reports-submitted: uint,
    accuracy-score: uint,
    active: bool
  }
)

(define-map farmers
  principal
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    registered-at: uint,
    sales-completed: uint,
    total-revenue: uint,
    active: bool
  }
)

(define-map buyers
  principal
  {
    name: (string-ascii 100),
    registered-at: uint,
    purchases-completed: uint,
    total-spent: uint,
    reputation-score: uint,
    active: bool
  }
)

(define-map price-reports
  { commodity: (string-ascii 50), market: principal, report-id: uint }
  {
    price-per-unit: uint,
    quantity-available: uint,
    timestamp: uint,
    verified: bool,
    verification-count: uint
  }
)

(define-map commodity-report-count
  { commodity: (string-ascii 50), market: principal }
  uint
)

(define-map best-prices
  (string-ascii 50) ;; commodity
  {
    highest-price: uint,
    market: principal,
    last-updated: uint
  }
)

(define-map commodity-listings
  uint ;; listing-id
  {
    farmer: principal,
    commodity: (string-ascii 50),
    quantity: uint,
    asking-price: uint,
    created-at: uint,
    status: (string-ascii 20),
    buyer: (optional principal)
  }
)

(define-map sales
  uint
  {
    listing-id: uint,
    farmer: principal,
    buyer: principal,
    commodity: (string-ascii 50),
    quantity: uint,
    price: uint,
    total-amount: uint,
    completed-at: uint
  }
)

(define-map price-history
  { commodity: (string-ascii 50), timestamp-range: uint }
  {
    average-price: uint,
    min-price: uint,
    max-price: uint,
    report-count: uint
  }
)

;; Read-only functions
(define-read-only (get-market (market-addr principal))
  (map-get? markets market-addr)
)

(define-read-only (get-farmer (farmer-addr principal))
  (map-get? farmers farmer-addr)
)

(define-read-only (get-buyer (buyer-addr principal))
  (map-get? buyers buyer-addr)
)

(define-read-only (get-price-report (commodity (string-ascii 50)) (market principal) (report-id uint))
  (map-get? price-reports { commodity: commodity, market: market, report-id: report-id })
)

(define-read-only (get-commodity-report-count (commodity (string-ascii 50)) (market principal))
  (default-to u0 (map-get? commodity-report-count { commodity: commodity, market: market }))
)

(define-read-only (get-best-price (commodity (string-ascii 50)))
  (map-get? best-prices commodity)
)

(define-read-only (get-listing (listing-id uint))
  (map-get? commodity-listings listing-id)
)

(define-read-only (get-sale (sale-id uint))
  (map-get? sales sale-id)
)

(define-read-only (get-price-history (commodity (string-ascii 50)) (timestamp-range uint))
  (map-get? price-history { commodity: commodity, timestamp-range: timestamp-range })
)

(define-read-only (get-statistics)
  (ok {
    markets: (var-get market-count),
    farmers: (var-get farmer-count),
    buyers: (var-get buyer-count),
    reports: (var-get price-report-count),
    listings: (var-get listing-count),
    sales: (var-get sale-count)
  })
)

;; Public functions
(define-public (register-market (name (string-ascii 100)) (location (string-ascii 100)))
  (let
    (
      (market-addr tx-sender)
    )
    (asserts! (is-none (map-get? markets market-addr)) err-already-exists)
    (map-set markets market-addr
      {
        name: name,
        location: location,
        registered-at: block-height,
        reports-submitted: u0,
        accuracy-score: u100,
        active: true
      }
    )
    (var-set market-count (+ (var-get market-count) u1))
    (ok true)
  )
)

(define-public (register-farmer (name (string-ascii 100)) (location (string-ascii 100)))
  (let
    (
      (farmer-addr tx-sender)
    )
    (asserts! (is-none (map-get? farmers farmer-addr)) err-already-exists)
    (map-set farmers farmer-addr
      {
        name: name,
        location: location,
        registered-at: block-height,
        sales-completed: u0,
        total-revenue: u0,
        active: true
      }
    )
    (var-set farmer-count (+ (var-get farmer-count) u1))
    (ok true)
  )
)

(define-public (register-buyer (name (string-ascii 100)))
  (let
    (
      (buyer-addr tx-sender)
    )
    (asserts! (is-none (map-get? buyers buyer-addr)) err-already-exists)
    (map-set buyers buyer-addr
      {
        name: name,
        registered-at: block-height,
        purchases-completed: u0,
        total-spent: u0,
        reputation-score: u100,
        active: true
      }
    )
    (var-set buyer-count (+ (var-get buyer-count) u1))
    (ok true)
  )
)

(define-public (submit-price
  (commodity (string-ascii 50))
  (price-per-unit uint)
  (quantity-available uint)
  )
  (let
    (
      (market-addr tx-sender)
      (market-data (unwrap! (map-get? markets market-addr) err-not-market))
      (report-count (get-commodity-report-count commodity market-addr))
      (new-report-id (+ report-count u1))
    )
    (asserts! (get active market-data) err-unauthorized)
    (asserts! (> price-per-unit u0) err-invalid-price)
    (asserts! (> quantity-available u0) err-invalid-price)
    
    (map-set price-reports
      { commodity: commodity, market: market-addr, report-id: new-report-id }
      {
        price-per-unit: price-per-unit,
        quantity-available: quantity-available,
        timestamp: block-height,
        verified: false,
        verification-count: u0
      }
    )
    
    (map-set commodity-report-count
      { commodity: commodity, market: market-addr }
      new-report-id
    )
    
    (map-set markets market-addr
      (merge market-data
        { reports-submitted: (+ (get reports-submitted market-data) u1) }
      )
    )
    
    (var-set price-report-count (+ (var-get price-report-count) u1))
    (ok new-report-id)
  )
)

(define-public (verify-price (commodity (string-ascii 50)) (market principal) (report-id uint))
  (let
    (
      (report-data (unwrap! (map-get? price-reports { commodity: commodity, market: market, report-id: report-id }) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    
    (map-set price-reports
      { commodity: commodity, market: market, report-id: report-id }
      (merge report-data
        {
          verified: true,
          verification-count: (+ (get verification-count report-data) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (update-best-price (commodity (string-ascii 50)) (price uint) (market principal))
  (let
    (
      (current-best (map-get? best-prices commodity))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (asserts! (> price u0) err-invalid-price)
    
    (if (is-none current-best)
      (map-set best-prices commodity
        {
          highest-price: price,
          market: market,
          last-updated: block-height
        }
      )
      (if (> price (get highest-price (unwrap-panic current-best)))
        (map-set best-prices commodity
          {
            highest-price: price,
            market: market,
            last-updated: block-height
          }
        )
        false
      )
    )
    (ok true)
  )
)

(define-public (list-commodity
  (commodity (string-ascii 50))
  (quantity uint)
  (asking-price uint)
  )
  (let
    (
      (farmer-addr tx-sender)
      (farmer-data (unwrap! (map-get? farmers farmer-addr) err-not-farmer))
      (listing-id (+ (var-get listing-count) u1))
    )
    (asserts! (get active farmer-data) err-unauthorized)
    (asserts! (> quantity u0) err-invalid-price)
    (asserts! (> asking-price u0) err-invalid-price)
    
    (map-set commodity-listings listing-id
      {
        farmer: farmer-addr,
        commodity: commodity,
        quantity: quantity,
        asking-price: asking-price,
        created-at: block-height,
        status: "active",
        buyer: none
      }
    )
    
    (var-set listing-count listing-id)
    (ok listing-id)
  )
)

(define-public (coordinate-sale (listing-id uint) (offered-price uint))
  (let
    (
      (buyer-addr tx-sender)
      (buyer-data (unwrap! (map-get? buyers buyer-addr) err-not-found))
      (listing-data (unwrap! (map-get? commodity-listings listing-id) err-not-found))
      (farmer-data (unwrap! (map-get? farmers (get farmer listing-data)) err-not-found))
      (sale-id (+ (var-get sale-count) u1))
      (total-amount (* (get quantity listing-data) offered-price))
    )
    (asserts! (get active buyer-data) err-unauthorized)
    (asserts! (is-eq (get status listing-data) "active") err-listing-not-active)
    (asserts! (>= offered-price (get asking-price listing-data)) err-invalid-price)
    
    (map-set commodity-listings listing-id
      (merge listing-data
        {
          status: "sold",
          buyer: (some buyer-addr)
        }
      )
    )
    
    (map-set sales sale-id
      {
        listing-id: listing-id,
        farmer: (get farmer listing-data),
        buyer: buyer-addr,
        commodity: (get commodity listing-data),
        quantity: (get quantity listing-data),
        price: offered-price,
        total-amount: total-amount,
        completed-at: block-height
      }
    )
    
    (map-set farmers (get farmer listing-data)
      (merge farmer-data
        {
          sales-completed: (+ (get sales-completed farmer-data) u1),
          total-revenue: (+ (get total-revenue farmer-data) total-amount)
        }
      )
    )
    
    (map-set buyers buyer-addr
      (merge buyer-data
        {
          purchases-completed: (+ (get purchases-completed buyer-data) u1),
          total-spent: (+ (get total-spent buyer-data) total-amount)
        }
      )
    )
    
    (var-set sale-count sale-id)
    (ok sale-id)
  )
)

(define-public (update-market-accuracy (market-addr principal) (new-score uint))
  (let
    (
      (market-data (unwrap! (map-get? markets market-addr) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (asserts! (<= new-score u100) err-invalid-price)
    
    (map-set markets market-addr
      (merge market-data { accuracy-score: new-score })
    )
    (ok true)
  )
)

(define-public (record-price-history
  (commodity (string-ascii 50))
  (timestamp-range uint)
  (average-price uint)
  (min-price uint)
  (max-price uint)
  (report-count uint)
  )
  (begin
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (map-set price-history
      { commodity: commodity, timestamp-range: timestamp-range }
      {
        average-price: average-price,
        min-price: min-price,
        max-price: max-price,
        report-count: report-count
      }
    )
    (ok true)
  )
)

(define-public (update-buyer-reputation (buyer-addr principal) (new-score uint))
  (let
    (
      (buyer-data (unwrap! (map-get? buyers buyer-addr) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (asserts! (<= new-score u100) err-invalid-price)
    
    (map-set buyers buyer-addr
      (merge buyer-data { reputation-score: new-score })
    )
    (ok true)
  )
)

(define-public (deactivate-market (market-addr principal))
  (let
    (
      (market-data (unwrap! (map-get? markets market-addr) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (map-set markets market-addr
      (merge market-data { active: false })
    )
    (ok true)
  )
)

(define-public (cancel-listing (listing-id uint))
  (let
    (
      (listing-data (unwrap! (map-get? commodity-listings listing-id) err-not-found))
    )
    (asserts! (is-eq (get farmer listing-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status listing-data) "active") err-listing-not-active)
    
    (map-set commodity-listings listing-id
      (merge listing-data { status: "cancelled" })
    )
    (ok true)
  )
)


;; title: price-data-aggregator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

