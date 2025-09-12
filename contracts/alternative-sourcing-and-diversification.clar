;; Alternative Sourcing and Diversification Smart Contract
;; Manages supplier diversity and alternative sourcing for healthcare supply chain resilience

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_SUPPLIER_NOT_FOUND (err u101))
(define-constant ERR_INVALID_RISK_SCORE (err u102))
(define-constant ERR_INVALID_PERFORMANCE_SCORE (err u103))
(define-constant ERR_SUPPLIER_ALREADY_EXISTS (err u104))
(define-constant ERR_NO_SUPPLIERS_AVAILABLE (err u105))
(define-constant ERR_INVALID_SUPPLY_TYPE (err u106))

;; Data Variables
(define-data-var next-supplier-id uint u1)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var emergency-threshold uint u20) ;; Risk score threshold for emergency sourcing

;; Data Maps

;; Supplier information
(define-map suppliers
  { supplier-id: uint }
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    risk-score: uint, ;; 0-100 scale, lower is better
    performance-score: uint, ;; 0-100 scale, higher is better
    is-active: bool,
    certification-level: uint, ;; 1-5 scale
    last-updated: uint,
    total-orders: uint,
    successful-deliveries: uint
  }
)

;; Supplier capabilities for different supply types
(define-map supplier-capabilities
  { supplier-id: uint, supply-type: (string-ascii 50) }
  {
    can-supply: bool,
    capacity: uint,
    lead-time: uint, ;; in days
    unit-cost: uint,
    quality-rating: uint ;; 0-100
  }
)

;; Supply type definitions
(define-map supply-types
  { supply-type: (string-ascii 50) }
  {
    is-critical: bool,
    min-suppliers-required: uint,
    current-supplier-count: uint
  }
)

;; Sourcing preferences and rules
(define-map sourcing-rules
  { supply-type: (string-ascii 50) }
  {
    max-single-supplier-percentage: uint, ;; Max % from one supplier
    preferred-risk-threshold: uint,
    minimum-performance-score: uint,
    geographic-diversification-required: bool
  }
)

;; Emergency supplier network
(define-map emergency-suppliers
  { supplier-id: uint }
  {
    response-time: uint, ;; in hours
    emergency-capacity: uint,
    availability-24-7: bool,
    last-emergency-use: uint
  }
)

;; Read-only functions

;; Get supplier information
(define-read-only (get-supplier (supplier-id uint))
  (map-get? suppliers { supplier-id: supplier-id })
)

;; Get supplier capability for specific supply type
(define-read-only (get-supplier-capability (supplier-id uint) (supply-type (string-ascii 50)))
  (map-get? supplier-capabilities { supplier-id: supplier-id, supply-type: supply-type })
)

;; Get supply type information
(define-read-only (get-supply-type (supply-type (string-ascii 50)))
  (map-get? supply-types { supply-type: supply-type })
)

;; Get sourcing rules for supply type
(define-read-only (get-sourcing-rules (supply-type (string-ascii 50)))
  (map-get? sourcing-rules { supply-type: supply-type })
)

;; Calculate supplier reliability score (combines risk and performance)
(define-read-only (calculate-reliability-score (supplier-id uint))
  (match (get-supplier supplier-id)
    supplier-data
    (let (
      (risk-score (get risk-score supplier-data))
      (performance-score (get performance-score supplier-data))
      (success-rate (if (> (get total-orders supplier-data) u0)
                      (* (/ (get successful-deliveries supplier-data) (get total-orders supplier-data)) u100)
                      u0))
    )
      (some (+ (* (- u100 risk-score) u3) (* performance-score u4) (* success-rate u3)))
    )
    none
  )
)

;; Get recommended supplier for supply type based on reliability and capacity
(define-read-only (get-recommended-supplier (supply-type (string-ascii 50)))
  (let (
    (rules (get-sourcing-rules supply-type))
  )
    (match rules
      sourcing-rules-data
      (find-best-supplier supply-type (get minimum-performance-score sourcing-rules-data))
      none
    )
  )
)

;; Private helper function to find best supplier
(define-private (find-best-supplier (supply-type (string-ascii 50)) (min-performance uint))
  ;; This is a simplified version - in a real implementation, 
  ;; we would iterate through all suppliers and find the best match
  ;; For now, return supplier ID 1 if it exists and meets criteria
  (let (
    (supplier-data (get-supplier u1))
    (capability (get-supplier-capability u1 supply-type))
  )
    (if (and
          (is-some supplier-data)
          (is-some capability)
          (>= (get performance-score (unwrap-panic supplier-data)) min-performance)
          (get is-active (unwrap-panic supplier-data))
          (get can-supply (unwrap-panic capability))
        )
        (some u1)
        none
    )
  )
)

;; Check if geographic diversification is met
(define-read-only (check-geographic-diversification (supply-type (string-ascii 50)))
  ;; Simplified implementation - would check supplier locations in real version
  true
)

;; Public functions

;; Add new supplier
(define-public (add-supplier 
  (name (string-ascii 100)) 
  (location (string-ascii 100)) 
  (risk-score uint)
  (certification-level uint)
)
  (let (
    (supplier-id (var-get next-supplier-id))
  )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (<= risk-score u100) ERR_INVALID_RISK_SCORE)
    (asserts! (and (>= certification-level u1) (<= certification-level u5)) ERR_INVALID_RISK_SCORE)
    
    ;; Check if supplier already exists (simplified check)
    (asserts! (is-none (get-supplier supplier-id)) ERR_SUPPLIER_ALREADY_EXISTS)
    
    ;; Add supplier
    (map-set suppliers
      { supplier-id: supplier-id }
      {
        name: name,
        location: location,
        risk-score: risk-score,
        performance-score: u50, ;; Default neutral score
        is-active: true,
        certification-level: certification-level,
        last-updated: block-height,
        total-orders: u0,
        successful-deliveries: u0
      }
    )
    
    ;; Increment next supplier ID
    (var-set next-supplier-id (+ supplier-id u1))
    
    (ok supplier-id)
  )
)

;; Update supplier performance score
(define-public (update-supplier-performance (supplier-id uint) (performance-score uint) (total-orders uint) (successful-deliveries uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (<= performance-score u100) ERR_INVALID_PERFORMANCE_SCORE)
    
    (match (get-supplier supplier-id)
      supplier-data
      (begin
        (map-set suppliers
          { supplier-id: supplier-id }
          (merge supplier-data {
            performance-score: performance-score,
            last-updated: block-height,
            total-orders: total-orders,
            successful-deliveries: successful-deliveries
          })
        )
        (ok true)
      )
      ERR_SUPPLIER_NOT_FOUND
    )
  )
)

;; Add supplier capability for specific supply type
(define-public (add-supplier-capability
  (supplier-id uint)
  (supply-type (string-ascii 50))
  (capacity uint)
  (lead-time uint)
  (unit-cost uint)
  (quality-rating uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-supplier supplier-id)) ERR_SUPPLIER_NOT_FOUND)
    (asserts! (<= quality-rating u100) ERR_INVALID_PERFORMANCE_SCORE)
    
    (map-set supplier-capabilities
      { supplier-id: supplier-id, supply-type: supply-type }
      {
        can-supply: true,
        capacity: capacity,
        lead-time: lead-time,
        unit-cost: unit-cost,
        quality-rating: quality-rating
      }
    )
    
    (ok true)
  )
)

;; Register supply type
(define-public (register-supply-type
  (supply-type (string-ascii 50))
  (is-critical bool)
  (min-suppliers-required uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    
    (map-set supply-types
      { supply-type: supply-type }
      {
        is-critical: is-critical,
        min-suppliers-required: min-suppliers-required,
        current-supplier-count: u0
      }
    )
    
    (ok true)
  )
)

;; Set sourcing rules for supply type
(define-public (set-sourcing-rules
  (supply-type (string-ascii 50))
  (max-single-supplier-percentage uint)
  (preferred-risk-threshold uint)
  (minimum-performance-score uint)
  (geographic-diversification-required bool)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (<= max-single-supplier-percentage u100) ERR_INVALID_PERFORMANCE_SCORE)
    (asserts! (<= preferred-risk-threshold u100) ERR_INVALID_RISK_SCORE)
    (asserts! (<= minimum-performance-score u100) ERR_INVALID_PERFORMANCE_SCORE)
    
    (map-set sourcing-rules
      { supply-type: supply-type }
      {
        max-single-supplier-percentage: max-single-supplier-percentage,
        preferred-risk-threshold: preferred-risk-threshold,
        minimum-performance-score: minimum-performance-score,
        geographic-diversification-required: geographic-diversification-required
      }
    )
    
    (ok true)
  )
)

;; Activate/deactivate supplier
(define-public (set-supplier-status (supplier-id uint) (is-active bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    
    (match (get-supplier supplier-id)
      supplier-data
      (begin
        (map-set suppliers
          { supplier-id: supplier-id }
          (merge supplier-data { is-active: is-active, last-updated: block-height })
        )
        (ok true)
      )
      ERR_SUPPLIER_NOT_FOUND
    )
  )
)

;; Add supplier to emergency network
(define-public (add-emergency-supplier
  (supplier-id uint)
  (response-time uint)
  (emergency-capacity uint)
  (availability-24-7 bool)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get-supplier supplier-id)) ERR_SUPPLIER_NOT_FOUND)
    
    (map-set emergency-suppliers
      { supplier-id: supplier-id }
      {
        response-time: response-time,
        emergency-capacity: emergency-capacity,
        availability-24-7: availability-24-7,
        last-emergency-use: u0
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


;; title: alternative-sourcing-and-diversification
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

