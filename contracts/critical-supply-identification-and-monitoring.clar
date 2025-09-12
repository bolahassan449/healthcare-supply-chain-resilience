;; Critical Supply Identification and Monitoring Smart Contract
;; Tracks critical medical supplies and monitors inventory levels across healthcare facilities

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_SUPPLY_NOT_FOUND (err u201))
(define-constant ERR_FACILITY_NOT_FOUND (err u202))
(define-constant ERR_INVALID_QUANTITY (err u203))
(define-constant ERR_INVALID_THRESHOLD (err u204))
(define-constant ERR_SUPPLY_ALREADY_EXISTS (err u205))
(define-constant ERR_FACILITY_ALREADY_EXISTS (err u206))
(define-constant ERR_ALERT_NOT_FOUND (err u207))

;; Data Variables
(define-data-var next-supply-id uint u1)
(define-data-var next-facility-id uint u1)
(define-data-var next-alert-id uint u1)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var global-alert-enabled bool true)

;; Data Maps

;; Critical supply definitions
(define-map critical-supplies
  { supply-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50), ;; e.g., "medication", "equipment", "ppe"
    unit-of-measure: (string-ascii 20), ;; e.g., "units", "boxes", "liters"
    shelf-life-days: uint,
    is-temperature-sensitive: bool,
    regulatory-classification: (string-ascii 50),
    supplier-lead-time: uint, ;; in days
    last-updated: uint,
    is-active: bool
  }
)

;; Healthcare facility information
(define-map healthcare-facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    facility-type: (string-ascii 50), ;; "hospital", "clinic", "pharmacy"
    bed-capacity: uint,
    patient-volume: uint, ;; daily average
    is-active: bool,
    last-updated: uint
  }
)

;; Inventory levels for each supply at each facility
(define-map inventory-levels
  { supply-id: uint, facility-id: uint }
  {
    current-quantity: uint,
    reserved-quantity: uint, ;; allocated but not yet used
    min-threshold: uint, ;; minimum stock level
    max-threshold: uint, ;; maximum stock level
    reorder-point: uint, ;; automatic reorder trigger
    last-restock-date: uint,
    last-updated: uint,
    expiry-alert-date: uint ;; next expiry alert date
  }
)

;; Supply consumption patterns and predictions
(define-map consumption-patterns
  { supply-id: uint, facility-id: uint }
  {
    daily-average-consumption: uint,
    weekly-trend: int, ;; positive for increasing, negative for decreasing
    seasonal-factor: uint, ;; multiplier for seasonal adjustment
    last-30-days-consumption: uint,
    predicted-next-week: uint,
    consumption-volatility: uint ;; measure of consumption variability
  }
)

;; Alert system for low stock and other critical events
(define-map supply-alerts
  { alert-id: uint }
  {
    supply-id: uint,
    facility-id: uint,
    alert-type: (string-ascii 50), ;; "low-stock", "expiry-warning", "stockout", "overstocked"
    severity: uint, ;; 1-5 scale
    message: (string-ascii 200),
    created-at: uint,
    resolved-at: (optional uint),
    is-active: bool,
    auto-generated: bool
  }
)

;; Supply chain visibility tracking
(define-map supply-chain-events
  { supply-id: uint, facility-id: uint, event-id: uint }
  {
    event-type: (string-ascii 50), ;; "received", "consumed", "expired", "transferred"
    quantity: uint,
    batch-number: (string-ascii 50),
    supplier-name: (string-ascii 100),
    event-timestamp: uint,
    quality-check-passed: bool,
    notes: (string-ascii 200)
  }
)

;; Quality assurance data
(define-map quality-metrics
  { supply-id: uint, facility-id: uint }
  {
    temperature-compliance-rate: uint, ;; percentage
    batch-rejection-rate: uint, ;; percentage
    supplier-quality-score: uint, ;; 0-100
    last-quality-audit: uint,
    quality-certifications: (string-ascii 100)
  }
)

;; Read-only functions

;; Get critical supply information
(define-read-only (get-critical-supply (supply-id uint))
  (map-get? critical-supplies { supply-id: supply-id })
)

;; Get facility information
(define-read-only (get-facility (facility-id uint))
  (map-get? healthcare-facilities { facility-id: facility-id })
)

;; Get inventory level for specific supply at facility
(define-read-only (get-inventory-level (supply-id uint) (facility-id uint))
  (map-get? inventory-levels { supply-id: supply-id, facility-id: facility-id })
)

;; Get consumption pattern for supply at facility
(define-read-only (get-consumption-pattern (supply-id uint) (facility-id uint))
  (map-get? consumption-patterns { supply-id: supply-id, facility-id: facility-id })
)

;; Get alert information
(define-read-only (get-alert (alert-id uint))
  (map-get? supply-alerts { alert-id: alert-id })
)

;; Check if supply level is below threshold
(define-read-only (is-below-threshold (supply-id uint) (facility-id uint))
  (match (get-inventory-level supply-id facility-id)
    inventory-data
    (< (get current-quantity inventory-data) (get min-threshold inventory-data))
    false
  )
)

;; Calculate days of supply remaining
(define-read-only (calculate-days-remaining (supply-id uint) (facility-id uint))
  (let (
    (inventory (get-inventory-level supply-id facility-id))
    (pattern (get-consumption-pattern supply-id facility-id))
  )
    (match inventory
      inventory-data
      (match pattern
        pattern-data
        (let (
          (current-qty (get current-quantity inventory-data))
          (daily-consumption (get daily-average-consumption pattern-data))
        )
          (if (> daily-consumption u0)
            (some (/ current-qty daily-consumption))
            none
          )
        )
        none
      )
      none
    )
  )
)

;; Get supply status summary
(define-read-only (get-supply-status (supply-id uint) (facility-id uint))
  (let (
    (inventory (get-inventory-level supply-id facility-id))
    (days-remaining (calculate-days-remaining supply-id facility-id))
    (below-threshold (is-below-threshold supply-id facility-id))
  )
    (match inventory
      inventory-data
      (some {
        current-quantity: (get current-quantity inventory-data),
        min-threshold: (get min-threshold inventory-data),
        days-remaining: (default-to u0 days-remaining),
        below-threshold: below-threshold,
        last-updated: (get last-updated inventory-data)
      })
      none
    )
  )
)

;; Get quality metrics
(define-read-only (get-quality-metrics (supply-id uint) (facility-id uint))
  (map-get? quality-metrics { supply-id: supply-id, facility-id: facility-id })
)

;; Public functions

;; Register new critical supply
(define-public (register-critical-supply
  (name (string-ascii 100))
  (category (string-ascii 50))
  (unit-of-measure (string-ascii 20))
  (shelf-life-days uint)
  (is-temperature-sensitive bool)
  (regulatory-classification (string-ascii 50))
  (supplier-lead-time uint)
)
  (let (
    (supply-id (var-get next-supply-id))
  )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    
    (map-set critical-supplies
      { supply-id: supply-id }
      {
        name: name,
        category: category,
        unit-of-measure: unit-of-measure,
        shelf-life-days: shelf-life-days,
        is-temperature-sensitive: is-temperature-sensitive,
        regulatory-classification: regulatory-classification,
        supplier-lead-time: supplier-lead-time,
        last-updated: block-height,
        is-active: true
      }
    )
    
    (var-set next-supply-id (+ supply-id u1))
    (ok supply-id)
  )
)

;; Register healthcare facility
(define-public (register-facility
  (name (string-ascii 100))
  (location (string-ascii 100))
  (facility-type (string-ascii 50))
  (bed-capacity uint)
  (patient-volume uint)
)
  (let (
    (facility-id (var-get next-facility-id))
  )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    
    (map-set healthcare-facilities
      { facility-id: facility-id }
      {
        name: name,
        location: location,
        facility-type: facility-type,
        bed-capacity: bed-capacity,
        patient-volume: patient-volume,
        is-active: true,
        last-updated: block-height
      }
    )
    
    (var-set next-facility-id (+ facility-id u1))
    (ok facility-id)
  )
)

;; Update inventory levels
(define-public (update-inventory
  (supply-id uint)
  (facility-id uint)
  (current-quantity uint)
  (reserved-quantity uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-critical-supply supply-id)) ERR_SUPPLY_NOT_FOUND)
    (asserts! (is-some (get-facility facility-id)) ERR_FACILITY_NOT_FOUND)
    
    (match (get-inventory-level supply-id facility-id)
      existing-inventory
      ;; Update existing inventory
      (begin
        (map-set inventory-levels
          { supply-id: supply-id, facility-id: facility-id }
          (merge existing-inventory {
            current-quantity: current-quantity,
            reserved-quantity: reserved-quantity,
            last-updated: block-height
          })
        )
        
        (ok true)
      )
      ;; Create new inventory record
      (begin
        (map-set inventory-levels
          { supply-id: supply-id, facility-id: facility-id }
          {
            current-quantity: current-quantity,
            reserved-quantity: reserved-quantity,
            min-threshold: u10, ;; default minimum
            max-threshold: u1000, ;; default maximum
            reorder-point: u20, ;; default reorder point
            last-restock-date: block-height,
            last-updated: block-height,
            expiry-alert-date: (+ block-height u8640) ;; ~30 days in blocks
          }
        )
        (ok true)
      )
    )
  )
)

;; Set alert thresholds for supply at facility
(define-public (set-alert-thresholds
  (supply-id uint)
  (facility-id uint)
  (min-threshold uint)
  (max-threshold uint)
  (reorder-point uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-critical-supply supply-id)) ERR_SUPPLY_NOT_FOUND)
    (asserts! (is-some (get-facility facility-id)) ERR_FACILITY_NOT_FOUND)
    (asserts! (<= min-threshold max-threshold) ERR_INVALID_THRESHOLD)
    
    (match (get-inventory-level supply-id facility-id)
      existing-inventory
      (begin
        (map-set inventory-levels
          { supply-id: supply-id, facility-id: facility-id }
          (merge existing-inventory {
            min-threshold: min-threshold,
            max-threshold: max-threshold,
            reorder-point: reorder-point,
            last-updated: block-height
          })
        )
        (ok true)
      )
      ERR_SUPPLY_NOT_FOUND
    )
  )
)

;; Update consumption patterns
(define-public (update-consumption-pattern
  (supply-id uint)
  (facility-id uint)
  (daily-average uint)
  (weekly-trend int)
  (last-30-days uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-critical-supply supply-id)) ERR_SUPPLY_NOT_FOUND)
    (asserts! (is-some (get-facility facility-id)) ERR_FACILITY_NOT_FOUND)
    
    (map-set consumption-patterns
      { supply-id: supply-id, facility-id: facility-id }
      {
        daily-average-consumption: daily-average,
        weekly-trend: weekly-trend,
        seasonal-factor: u100, ;; default no seasonal adjustment
        last-30-days-consumption: last-30-days,
        predicted-next-week: (* daily-average u7), ;; simple prediction
        consumption-volatility: u10 ;; default low volatility
      }
    )
    
    (ok true)
  )
)

;; Create manual alert
(define-public (create-alert
  (supply-id uint)
  (facility-id uint)
  (alert-type (string-ascii 50))
  (severity uint)
  (message (string-ascii 200))
)
  (let (
    (alert-id (var-get next-alert-id))
  )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-critical-supply supply-id)) ERR_SUPPLY_NOT_FOUND)
    (asserts! (is-some (get-facility facility-id)) ERR_FACILITY_NOT_FOUND)
    (asserts! (and (>= severity u1) (<= severity u5)) ERR_INVALID_THRESHOLD)
    
    (map-set supply-alerts
      { alert-id: alert-id }
      {
        supply-id: supply-id,
        facility-id: facility-id,
        alert-type: alert-type,
        severity: severity,
        message: message,
        created-at: block-height,
        resolved-at: none,
        is-active: true,
        auto-generated: false
      }
    )
    
    (var-set next-alert-id (+ alert-id u1))
    (ok alert-id)
  )
)

;; Private function to create low stock alert
(define-private (create-low-stock-alert (supply-id uint) (facility-id uint) (current-qty uint))
  (let (
    (alert-id (var-get next-alert-id))
    (alert-message "Low stock alert: Supply level below minimum threshold")
  )
    (map-set supply-alerts
      { alert-id: alert-id }
      {
        supply-id: supply-id,
        facility-id: facility-id,
        alert-type: "low-stock",
        severity: u3,
        message: alert-message,
        created-at: block-height,
        resolved-at: none,
        is-active: true,
        auto-generated: true
      }
    )
    
    (var-set next-alert-id (+ alert-id u1))
    (ok alert-id)
  )
)

;; Resolve alert
(define-public (resolve-alert (alert-id uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    
    (match (get-alert alert-id)
      alert-data
      (begin
        (map-set supply-alerts
          { alert-id: alert-id }
          (merge alert-data {
            resolved-at: (some block-height),
            is-active: false
          })
        )
        (ok true)
      )
      ERR_ALERT_NOT_FOUND
    )
  )
)

;; Update quality metrics
(define-public (update-quality-metrics
  (supply-id uint)
  (facility-id uint)
  (temperature-compliance uint)
  (batch-rejection-rate uint)
  (supplier-quality-score uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-critical-supply supply-id)) ERR_SUPPLY_NOT_FOUND)
    (asserts! (is-some (get-facility facility-id)) ERR_FACILITY_NOT_FOUND)
    (asserts! (<= temperature-compliance u100) ERR_INVALID_THRESHOLD)
    (asserts! (<= batch-rejection-rate u100) ERR_INVALID_THRESHOLD)
    (asserts! (<= supplier-quality-score u100) ERR_INVALID_THRESHOLD)
    
    (map-set quality-metrics
      { supply-id: supply-id, facility-id: facility-id }
      {
        temperature-compliance-rate: temperature-compliance,
        batch-rejection-rate: batch-rejection-rate,
        supplier-quality-score: supplier-quality-score,
        last-quality-audit: block-height,
        quality-certifications: "ISO-9001,ISO-13485"
      }
    )
    
    (ok true)
  )
)

;; Update contract admin
(define-public (update-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)


;; title: critical-supply-identification-and-monitoring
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

