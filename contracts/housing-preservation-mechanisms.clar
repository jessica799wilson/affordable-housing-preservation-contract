;; Affordable Housing Preservation Mechanisms Contract
;; 
;; This contract implements comprehensive mechanisms for preserving affordable housing
;; through rent stabilization, affordability tracking, and incentive programs.
;; It provides tools for monitoring compliance, managing preservation funds,
;; and ensuring long-term housing affordability.

;; ============================================================================
;; CONSTANTS AND ERROR CODES
;; ============================================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROPERTY-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-REGISTERED (err u102))
(define-constant ERR-INVALID-RENT (err u103))
(define-constant ERR-INVALID-PARAMETERS (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))
(define-constant ERR-EXPIRED-AFFORDABILITY (err u106))
(define-constant ERR-RENT-INCREASE-TOO-HIGH (err u107))
(define-constant ERR-NOT-OWNER (err u108))
(define-constant ERR-COMPLIANCE-VIOLATION (err u109))
(define-constant ERR-INVALID-INCENTIVE-CLAIM (err u110))

;; Constants for rent control calculations
(define-constant MAX-ANNUAL-RENT-INCREASE u5) ;; 5% maximum annual increase
(define-constant INCENTIVE-TOKEN-MULTIPLIER u1000) ;; Base incentive multiplier
(define-constant COMPLIANCE-CHECK-INTERVAL u52560) ;; ~1 year in blocks
(define-constant EMERGENCY-PROTECTION-PERIOD u26280) ;; ~6 months in blocks

;; Affordability levels (Area Median Income percentages)
(define-constant AMI-30-PERCENT u30)
(define-constant AMI-50-PERCENT u50)
(define-constant AMI-80-PERCENT u80)
(define-constant AMI-120-PERCENT u120)

;; ============================================================================
;; DATA STRUCTURES
;; ============================================================================

;; Contract owner for administrative functions
(define-data-var contract-owner principal tx-sender)

;; Global preservation fund balance
(define-data-var preservation-fund-balance uint u0)

;; Total properties under preservation
(define-data-var total-preserved-properties uint u0)

;; Emergency protection mode
(define-data-var emergency-protection-active bool false)

;; Property information map
(define-map properties 
  { property-id: uint }
  {
    owner: principal,
    address: (string-ascii 256),
    affordability-level: uint,
    max-rent: uint,
    current-rent: uint,
    last-rent-increase: uint,
    affordability-expiration: uint,
    compliance-status: bool,
    last-compliance-check: uint,
    preservation-incentives-earned: uint,
    created-at: uint
  }
)

;; Rent history tracking
(define-map rent-history
  { property-id: uint, timestamp: uint }
  {
    previous-rent: uint,
    new-rent: uint,
    increase-percentage: uint,
    reason: (string-ascii 128),
    approved-by: principal
  }
)

;; Preservation incentive claims
(define-map incentive-claims
  { property-id: uint, claim-period: uint }
  {
    owner: principal,
    amount: uint,
    compliance-score: uint,
    claimed-at: uint,
    status: (string-ascii 32)
  }
)

;; Property owner balances (for incentive tokens)
(define-map owner-balances
  { owner: principal }
  { balance: uint }
)

;; Authorized administrators
(define-map authorized-admins
  { admin: principal }
  { authorized: bool, role: (string-ascii 64) }
)

;; Property compliance violations
(define-map compliance-violations
  { property-id: uint, violation-id: uint }
  {
    violation-type: (string-ascii 128),
    description: (string-ascii 512),
    severity: uint,
    reported-at: uint,
    resolved: bool,
    resolution-date: (optional uint)
  }
)

;; ============================================================================
;; AUTHORIZATION FUNCTIONS
;; ============================================================================

;; Check if sender is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

;; Check if sender is authorized admin
(define-private (is-authorized-admin)
  (or 
    (is-contract-owner)
    (default-to false (get authorized (map-get? authorized-admins { admin: tx-sender })))
  )
)

;; Add authorized administrator
(define-public (add-admin (admin principal) (role (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-admins 
      { admin: admin }
      { authorized: true, role: role }
    ))
  )
)

;; Remove authorized administrator
(define-public (remove-admin (admin principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (map-delete authorized-admins { admin: admin }))
  )
)

;; ============================================================================
;; PROPERTY REGISTRATION AND MANAGEMENT
;; ============================================================================

;; Register a new affordable housing property
(define-public (register-affordable-property 
  (property-id uint)
  (owner principal)
  (address (string-ascii 256))
  (affordability-level uint)
  (max-rent uint)
  (affordability-duration uint)
)
  (let (
    (current-block block-height)
    (expiration-block (+ current-block affordability-duration))
  )
    (asserts! (is-authorized-admin) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? properties { property-id: property-id })) ERR-ALREADY-REGISTERED)
    (asserts! (and (> max-rent u0) (> affordability-duration u0)) ERR-INVALID-PARAMETERS)
    (asserts! (or (is-eq affordability-level AMI-30-PERCENT)
                  (is-eq affordability-level AMI-50-PERCENT)
                  (is-eq affordability-level AMI-80-PERCENT)
                  (is-eq affordability-level AMI-120-PERCENT)) ERR-INVALID-PARAMETERS)
    
    (map-set properties
      { property-id: property-id }
      {
        owner: owner,
        address: address,
        affordability-level: affordability-level,
        max-rent: max-rent,
        current-rent: max-rent,
        last-rent-increase: current-block,
        affordability-expiration: expiration-block,
        compliance-status: true,
        last-compliance-check: current-block,
        preservation-incentives-earned: u0,
        created-at: current-block
      }
    )
    
    ;; Update total preserved properties counter
    (var-set total-preserved-properties (+ (var-get total-preserved-properties) u1))
    
    (ok property-id)
  )
)

;; Update property information
(define-public (update-property-info
  (property-id uint)
  (new-address (optional (string-ascii 256)))
  (new-max-rent (optional uint))
)
  (let (
    (property (unwrap! (map-get? properties { property-id: property-id }) ERR-PROPERTY-NOT-FOUND))
  )
    (asserts! (or (is-authorized-admin) 
                  (is-eq tx-sender (get owner property))) ERR-NOT-AUTHORIZED)
    
    (map-set properties
      { property-id: property-id }
      (merge property {
        address: (default-to (get address property) new-address),
        max-rent: (default-to (get max-rent property) new-max-rent)
      })
    )
    
    (ok true)
  )
)

;; ============================================================================
;; RENT STABILIZATION FUNCTIONS
;; ============================================================================

;; Calculate maximum allowed rent increase
(define-private (calculate-max-rent-increase (current-rent uint))
  (/ (* current-rent MAX-ANNUAL-RENT-INCREASE) u100)
)

;; Request rent increase
(define-public (request-rent-increase
  (property-id uint)
  (new-rent uint)
  (reason (string-ascii 128))
)
  (let (
    (property (unwrap! (map-get? properties { property-id: property-id }) ERR-PROPERTY-NOT-FOUND))
    (current-rent (get current-rent property))
    (max-increase (calculate-max-rent-increase current-rent))
    (proposed-increase (- new-rent current-rent))
    (increase-percentage (/ (* proposed-increase u100) current-rent))
    (current-block block-height)
    (time-since-last-increase (- current-block (get last-rent-increase property)))
  )
    (asserts! (is-eq tx-sender (get owner property)) ERR-NOT-OWNER)
    (asserts! (> new-rent current-rent) ERR-INVALID-RENT)
    (asserts! (<= new-rent (get max-rent property)) ERR-INVALID-RENT)
    (asserts! (>= time-since-last-increase COMPLIANCE-CHECK-INTERVAL) ERR-RENT-INCREASE-TOO-HIGH)
    
    ;; Check if emergency protection is active
    (if (var-get emergency-protection-active)
      ERR-RENT-INCREASE-TOO-HIGH
      (begin
        (asserts! (<= proposed-increase max-increase) ERR-RENT-INCREASE-TOO-HIGH)
        
        ;; Record rent history
        (map-set rent-history
          { property-id: property-id, timestamp: current-block }
          {
            previous-rent: current-rent,
            new-rent: new-rent,
            increase-percentage: increase-percentage,
            reason: reason,
            approved-by: tx-sender
          }
        )
        
        ;; Update property rent information
        (map-set properties
          { property-id: property-id }
          (merge property {
            current-rent: new-rent,
            last-rent-increase: current-block
          })
        )
        
        (ok new-rent)
      )
    )
  )
)

;; Emergency rent protection activation
(define-public (activate-emergency-protection)
  (begin
    (asserts! (is-authorized-admin) ERR-NOT-AUTHORIZED)
    (var-set emergency-protection-active true)
    (ok true)
  )
)

;; Deactivate emergency rent protection
(define-public (deactivate-emergency-protection)
  (begin
    (asserts! (is-authorized-admin) ERR-NOT-AUTHORIZED)
    (var-set emergency-protection-active false)
    (ok true)
  )
)

;; ============================================================================
;; PRESERVATION INCENTIVE FUNCTIONS
;; ============================================================================

;; Calculate preservation incentives based on compliance
(define-private (calculate-incentive-amount (property-id uint) (compliance-score uint))
  (let (
    (property (unwrap-panic (map-get? properties { property-id: property-id })))
    (affordability-level (get affordability-level property))
    (base-amount (* (get max-rent property) INCENTIVE-TOKEN-MULTIPLIER))
    (level-multiplier 
      (if (is-eq affordability-level AMI-30-PERCENT) u200
      (if (is-eq affordability-level AMI-50-PERCENT) u150
      (if (is-eq affordability-level AMI-80-PERCENT) u100
          u50))))
    (compliance-multiplier (/ compliance-score u100))
  )
    (/ (* (* base-amount level-multiplier) compliance-multiplier) u10000)
  )
)

;; Claim preservation incentives
(define-public (claim-preservation-incentives (property-id uint) (claim-period uint))
  (let (
    (property (unwrap! (map-get? properties { property-id: property-id }) ERR-PROPERTY-NOT-FOUND))
    (current-block block-height)
    (compliance-score (if (get compliance-status property) u100 u0))
    (incentive-amount (calculate-incentive-amount property-id compliance-score))
  )
    (asserts! (is-eq tx-sender (get owner property)) ERR-NOT-OWNER)
    (asserts! (get compliance-status property) ERR-COMPLIANCE-VIOLATION)
    (asserts! (< (get affordability-expiration property) current-block) ERR-EXPIRED-AFFORDABILITY)
    (asserts! (is-none (map-get? incentive-claims { property-id: property-id, claim-period: claim-period })) ERR-INVALID-INCENTIVE-CLAIM)
    
    ;; Record incentive claim
    (map-set incentive-claims
      { property-id: property-id, claim-period: claim-period }
      {
        owner: tx-sender,
        amount: incentive-amount,
        compliance-score: compliance-score,
        claimed-at: current-block,
        status: "claimed"
      }
    )
    
    ;; Update owner balance
    (let (
      (current-balance (default-to u0 (get balance (map-get? owner-balances { owner: tx-sender }))))
    )
      (map-set owner-balances
        { owner: tx-sender }
        { balance: (+ current-balance incentive-amount) }
      )
    )
    
    ;; Update property incentives earned
    (map-set properties
      { property-id: property-id }
      (merge property {
        preservation-incentives-earned: (+ (get preservation-incentives-earned property) incentive-amount)
      })
    )
    
    (ok incentive-amount)
  )
)

;; Add funds to preservation fund
(define-public (add-to-preservation-fund (amount uint))
  (begin
    (asserts! (is-authorized-admin) ERR-NOT-AUTHORIZED)
    (var-set preservation-fund-balance (+ (var-get preservation-fund-balance) amount))
    (ok (var-get preservation-fund-balance))
  )
)

;; ============================================================================
;; COMPLIANCE MONITORING FUNCTIONS
;; ============================================================================

;; Report compliance violation
(define-public (report-compliance-violation
  (property-id uint)
  (violation-id uint)
  (violation-type (string-ascii 128))
  (description (string-ascii 512))
  (severity uint)
)
  (let (
    (property (unwrap! (map-get? properties { property-id: property-id }) ERR-PROPERTY-NOT-FOUND))
    (current-block block-height)
  )
    (asserts! (is-authorized-admin) ERR-NOT-AUTHORIZED)
    (asserts! (and (> severity u0) (<= severity u5)) ERR-INVALID-PARAMETERS)
    
    ;; Record violation
    (map-set compliance-violations
      { property-id: property-id, violation-id: violation-id }
      {
        violation-type: violation-type,
        description: description,
        severity: severity,
        reported-at: current-block,
        resolved: false,
        resolution-date: none
      }
    )
    
    ;; Update property compliance status for severe violations
    (if (>= severity u4)
      (map-set properties
        { property-id: property-id }
        (merge property { compliance-status: false })
      )
      true
    )
    
    (ok violation-id)
  )
)

;; Resolve compliance violation
(define-public (resolve-compliance-violation
  (property-id uint)
  (violation-id uint)
)
  (let (
    (violation (unwrap! (map-get? compliance-violations { property-id: property-id, violation-id: violation-id }) ERR-PROPERTY-NOT-FOUND))
    (property (unwrap! (map-get? properties { property-id: property-id }) ERR-PROPERTY-NOT-FOUND))
    (current-block block-height)
  )
    (asserts! (is-authorized-admin) ERR-NOT-AUTHORIZED)
    (asserts! (not (get resolved violation)) ERR-INVALID-PARAMETERS)
    
    ;; Mark violation as resolved
    (map-set compliance-violations
      { property-id: property-id, violation-id: violation-id }
      (merge violation {
        resolved: true,
        resolution-date: (some current-block)
      })
    )
    
    ;; Update property compliance status if it was affected
    (if (>= (get severity violation) u4)
      (map-set properties
        { property-id: property-id }
        (merge property { 
          compliance-status: true,
          last-compliance-check: current-block
        })
      )
      true
    )
    
    (ok true)
  )
)

;; ============================================================================
;; READ-ONLY FUNCTIONS
;; ============================================================================

;; Get property information
(define-read-only (get-property-info (property-id uint))
  (map-get? properties { property-id: property-id })
)

;; Get rent history for property
(define-read-only (get-rent-history (property-id uint) (timestamp uint))
  (map-get? rent-history { property-id: property-id, timestamp: timestamp })
)

;; Get owner balance
(define-read-only (get-owner-balance (owner principal))
  (default-to u0 (get balance (map-get? owner-balances { owner: owner })))
)

;; Get compliance violation details
(define-read-only (get-compliance-violation (property-id uint) (violation-id uint))
  (map-get? compliance-violations { property-id: property-id, violation-id: violation-id })
)

;; Get preservation fund balance
(define-read-only (get-preservation-fund-balance)
  (var-get preservation-fund-balance)
)

;; Get total preserved properties
(define-read-only (get-total-preserved-properties)
  (var-get total-preserved-properties)
)

;; Check if emergency protection is active
(define-read-only (is-emergency-protection-active)
  (var-get emergency-protection-active)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Check if principal is authorized admin
(define-read-only (is-admin (admin principal))
  (default-to false (get authorized (map-get? authorized-admins { admin: admin })))
)

;; Calculate current compliance score for property
(define-read-only (calculate-compliance-score (property-id uint))
  (let (
    (property (map-get? properties { property-id: property-id }))
  )
    (match property
      prop
        (if (get compliance-status prop)
          u100  ;; Perfect compliance
          u0    ;; Non-compliant
        )
      u0  ;; Property not found
    )
  )
)
