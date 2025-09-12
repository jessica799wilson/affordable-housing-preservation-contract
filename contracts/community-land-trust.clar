;; Community Land Trust Management Contract
;; 
;; This contract implements a comprehensive community land trust system for
;; democratic governance, equity building, and long-term stewardship of
;; affordable housing and community resources.

;; ============================================================================
;; CONSTANTS AND ERROR CODES
;; ============================================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-MEMBER-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-MEMBER (err u202))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u203))
(define-constant ERR-VOTING-PERIOD-EXPIRED (err u204))
(define-constant ERR-VOTING-PERIOD-ACTIVE (err u205))
(define-constant ERR-ALREADY-VOTED (err u206))
(define-constant ERR-INVALID-PARAMETERS (err u207))
(define-constant ERR-INSUFFICIENT-FUNDS (err u208))
(define-constant ERR-EQUITY-SHARE-NOT-FOUND (err u209))
(define-constant ERR-TRANSFER-NOT-ALLOWED (err u210))
(define-constant ERR-INVALID-EQUITY-AMOUNT (err u211))
(define-constant ERR-RESOURCE-NOT-FOUND (err u212))
(define-constant ERR-STEWARDSHIP-VIOLATION (err u213))
(define-constant ERR-MINIMUM-THRESHOLD-NOT-MET (err u214))

;; Governance constants
(define-constant MIN-VOTING-PERIOD u4320)     ;; ~3 days in blocks
(define-constant MAX-VOTING-PERIOD u43200)    ;; ~30 days in blocks
(define-constant QUORUM-PERCENTAGE u25)       ;; 25% quorum required
(define-constant SUPER-MAJORITY-PERCENTAGE u67) ;; 67% for major decisions
(define-constant SIMPLE-MAJORITY-PERCENTAGE u51) ;; 51% for regular decisions

;; Membership tiers and voting weights
(define-constant RESIDENT-VOTING-WEIGHT u1)
(define-constant COMMUNITY-VOTING-WEIGHT u1)
(define-constant STEWARD-VOTING-WEIGHT u2)
(define-constant BOARD-VOTING-WEIGHT u3)

;; Equity building constants
(define-constant MIN-EQUITY-CONTRIBUTION u1000)  ;; Minimum initial contribution
(define-constant MAX-EQUITY-PERCENTAGE u30)      ;; Maximum equity percentage
(define-constant EQUITY-APPRECIATION-RATE u3)    ;; 3% annual appreciation
(define-constant RESALE-FEE-PERCENTAGE u1)       ;; 1% CLT resale fee

;; Resource management constants
(define-constant RESERVE-FUND-PERCENTAGE u10)    ;; 10% allocation to reserves
(define-constant MAINTENANCE-FUND-PERCENTAGE u15) ;; 15% for maintenance
(define-constant COMMUNITY-FUND-PERCENTAGE u5)   ;; 5% for community programs

;; ============================================================================
;; DATA STRUCTURES
;; ============================================================================

;; CLT governance and administration
(define-data-var clt-admin principal tx-sender)
(define-data-var total-members uint u0)
(define-data-var total-proposals uint u0)
(define-data-var clt-treasury-balance uint u0)
(define-data-var total-equity-shares uint u0)
(define-data-var clt-established-date uint u0)

;; Member information
(define-map members
  { member-id: principal }
  {
    membership-type: (string-ascii 64),
    voting-weight: uint,
    equity-shares: uint,
    join-date: uint,
    active-status: bool,
    contributions: uint,
    stewardship-score: uint,
    last-activity: uint
  }
)

;; Governance proposals
(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 256),
    description: (string-ascii 1024),
    proposal-type: (string-ascii 64),
    voting-start: uint,
    voting-end: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes: uint,
    quorum-required: uint,
    threshold-required: uint,
    status: (string-ascii 32),
    executed: bool
  }
)

;; Individual votes on proposals
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote-choice: bool,        ;; true for yes, false for no
    voting-weight: uint,
    timestamp: uint
  }
)

;; Equity shares and ownership
(define-map equity-shares
  { member: principal }
  {
    shares-owned: uint,
    initial-investment: uint,
    current-value: uint,
    acquisition-date: uint,
    appreciation-earned: uint,
    resale-restrictions: bool
  }
)

;; Community resources and assets
(define-map community-resources
  { resource-id: uint }
  {
    resource-type: (string-ascii 128),
    description: (string-ascii 512),
    location: (string-ascii 256),
    steward: principal,
    acquisition-cost: uint,
    current-value: uint,
    maintenance-fund: uint,
    usage-restrictions: (string-ascii 256),
    created-at: uint
  }
)

;; Stewardship responsibilities and tracking
(define-map stewardship-records
  { resource-id: uint, period: uint }
  {
    steward: principal,
    maintenance-completed: uint,
    community-impact-score: uint,
    financial-stewardship: uint,
    compliance-status: bool,
    period-start: uint,
    period-end: uint
  }
)

;; Financial transactions and allocations
(define-map financial-allocations
  { allocation-id: uint }
  {
    allocation-type: (string-ascii 64),
    amount: uint,
    recipient: principal,
    purpose: (string-ascii 256),
    approved-by-proposal: uint,
    executed: bool,
    execution-date: (optional uint)
  }
)

;; Community programs and initiatives
(define-map community-programs
  { program-id: uint }
  {
    program-name: (string-ascii 128),
    description: (string-ascii 512),
    coordinator: principal,
    funding-allocated: uint,
    funding-used: uint,
    participants: uint,
    start-date: uint,
    end-date: uint,
    impact-metrics: uint
  }
)

;; ============================================================================
;; AUTHORIZATION AND MEMBERSHIP FUNCTIONS
;; ============================================================================

;; Check if sender is CLT admin
(define-private (is-clt-admin)
  (is-eq tx-sender (var-get clt-admin))
)

;; Check if sender is active member
(define-private (is-active-member (member principal))
  (match (map-get? members { member-id: member })
    member-info (get active-status member-info)
    false
  )
)

;; Get member voting weight
(define-private (get-member-voting-weight (member principal))
  (default-to u0 (get voting-weight (map-get? members { member-id: member })))
)

;; Add new member to the community land trust
(define-public (add-member
  (new-member principal)
  (membership-type (string-ascii 64))
  (initial-contribution uint)
)
  (let (
    (voting-weight (get-membership-voting-weight membership-type))
    (current-block block-height)
  )
    (asserts! (is-clt-admin) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? members { member-id: new-member })) ERR-ALREADY-MEMBER)
    (asserts! (>= initial-contribution MIN-EQUITY-CONTRIBUTION) ERR-INVALID-PARAMETERS)
    
    (map-set members
      { member-id: new-member }
      {
        membership-type: membership-type,
        voting-weight: voting-weight,
        equity-shares: u0,
        join-date: current-block,
        active-status: true,
        contributions: initial-contribution,
        stewardship-score: u100, ;; Starting score
        last-activity: current-block
      }
    )
    
    ;; Update member counter
    (var-set total-members (+ (var-get total-members) u1))
    
    ;; Add to treasury
    (var-set clt-treasury-balance (+ (var-get clt-treasury-balance) initial-contribution))
    
    (ok new-member)
  )
)

;; Get voting weight based on membership type
(define-private (get-membership-voting-weight (membership-type (string-ascii 64)))
  (if (is-eq membership-type "resident")
    RESIDENT-VOTING-WEIGHT
    (if (is-eq membership-type "community")
      COMMUNITY-VOTING-WEIGHT
      (if (is-eq membership-type "steward")
        STEWARD-VOTING-WEIGHT
        (if (is-eq membership-type "board")
          BOARD-VOTING-WEIGHT
          u1  ;; Default weight
        )
      )
    )
  )
)

;; Update member status
(define-public (update-member-status
  (member principal)
  (active bool)
  (new-stewardship-score (optional uint))
)
  (let (
    (member-info (unwrap! (map-get? members { member-id: member }) ERR-MEMBER-NOT-FOUND))
    (current-block block-height)
  )
    (asserts! (is-clt-admin) ERR-NOT-AUTHORIZED)
    
    (map-set members
      { member-id: member }
      (merge member-info {
        active-status: active,
        stewardship-score: (default-to (get stewardship-score member-info) new-stewardship-score),
        last-activity: current-block
      })
    )
    
    (ok true)
  )
)

;; ============================================================================
;; GOVERNANCE AND PROPOSAL FUNCTIONS
;; ============================================================================

;; Create a new governance proposal
(define-public (create-proposal
  (title (string-ascii 256))
  (description (string-ascii 1024))
  (proposal-type (string-ascii 64))
  (voting-period uint)
)
  (let (
    (proposal-id (+ (var-get total-proposals) u1))
    (current-block block-height)
    (voting-end (+ current-block voting-period))
    (total-voting-weight (calculate-total-voting-weight))
    (quorum (/ (* total-voting-weight QUORUM-PERCENTAGE) u100))
    (threshold (get-threshold-for-proposal-type proposal-type))
  )
    (asserts! (is-active-member tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= voting-period MIN-VOTING-PERIOD)
                   (<= voting-period MAX-VOTING-PERIOD)) ERR-INVALID-PARAMETERS)
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        title: title,
        description: description,
        proposal-type: proposal-type,
        voting-start: current-block,
        voting-end: voting-end,
        votes-for: u0,
        votes-against: u0,
        total-votes: u0,
        quorum-required: quorum,
        threshold-required: threshold,
        status: "active",
        executed: false
      }
    )
    
    (var-set total-proposals proposal-id)
    
    (ok proposal-id)
  )
)

;; Calculate total voting weight of all active members
(define-private (calculate-total-voting-weight)
  ;; Simplified calculation - in a real implementation, you'd iterate through all members
  (* (var-get total-members) u2) ;; Approximation for demo purposes
)

;; Get required threshold based on proposal type
(define-private (get-threshold-for-proposal-type (proposal-type (string-ascii 64)))
  (if (or (is-eq proposal-type "constitutional")
          (is-eq proposal-type "major-financial")
          (is-eq proposal-type "stewardship-change"))
    SUPER-MAJORITY-PERCENTAGE
    SIMPLE-MAJORITY-PERCENTAGE
  )
)

;; Cast vote on a proposal
(define-public (cast-vote
  (proposal-id uint)
  (vote-choice bool) ;; true for yes, false for no
)
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (voter-weight (get-member-voting-weight tx-sender))
    (current-block block-height)
  )
    (asserts! (is-active-member tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= current-block (get voting-end proposal)) ERR-VOTING-PERIOD-EXPIRED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    (asserts! (> voter-weight u0) ERR-NOT-AUTHORIZED)
    
    ;; Record the vote
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      {
        vote-choice: vote-choice,
        voting-weight: voter-weight,
        timestamp: current-block
      }
    )
    
    ;; Update proposal vote counts
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        votes-for: (if vote-choice 
                     (+ (get votes-for proposal) voter-weight)
                     (get votes-for proposal)),
        votes-against: (if vote-choice 
                        (get votes-against proposal)
                        (+ (get votes-against proposal) voter-weight)),
        total-votes: (+ (get total-votes proposal) voter-weight)
      })
    )
    
    (ok true)
  )
)

;; Execute approved proposal
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (current-block block-height)
    (votes-for (get votes-for proposal))
    (total-votes (get total-votes proposal))
    (approval-percentage (if (> total-votes u0) 
                          (/ (* votes-for u100) total-votes) 
                          u0))
  )
    (asserts! (is-clt-admin) ERR-NOT-AUTHORIZED)
    (asserts! (> current-block (get voting-end proposal)) ERR-VOTING-PERIOD-ACTIVE)
    (asserts! (not (get executed proposal)) ERR-INVALID-PARAMETERS)
    (asserts! (>= total-votes (get quorum-required proposal)) ERR-MINIMUM-THRESHOLD-NOT-MET)
    (asserts! (>= approval-percentage (get threshold-required proposal)) ERR-MINIMUM-THRESHOLD-NOT-MET)
    
    ;; Mark proposal as executed
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        status: "executed",
        executed: true
      })
    )
    
    ;; Execute proposal-specific actions based on type
    (execute-proposal-actions proposal-id (get proposal-type proposal))
    
    (ok true)
  )
)

;; Execute specific actions based on proposal type
(define-private (execute-proposal-actions (proposal-id uint) (proposal-type (string-ascii 64)))
  ;; Simplified implementation - would contain specific logic for each proposal type
  true
)

;; ============================================================================
;; EQUITY BUILDING AND OWNERSHIP FUNCTIONS
;; ============================================================================

;; Purchase equity shares in the CLT
(define-public (purchase-equity-shares
  (share-amount uint)
  (investment-amount uint)
)
  (let (
    (current-block block-height)
    (current-shares (default-to u0 (get shares-owned (map-get? equity-shares { member: tx-sender }))))
    (current-value (calculate-current-equity-value tx-sender))
  )
    (asserts! (is-active-member tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (> share-amount u0) (> investment-amount u0)) ERR-INVALID-PARAMETERS)
    (asserts! (<= (+ current-shares share-amount) 
                  (/ (* (var-get total-equity-shares) MAX-EQUITY-PERCENTAGE) u100)) 
              ERR-INVALID-EQUITY-AMOUNT)
    
    ;; Update or create equity record
    (map-set equity-shares
      { member: tx-sender }
      {
        shares-owned: (+ current-shares share-amount),
        initial-investment: (+ 
          (default-to u0 (get initial-investment (map-get? equity-shares { member: tx-sender })))
          investment-amount),
        current-value: (+ current-value investment-amount),
        acquisition-date: current-block,
        appreciation-earned: (default-to u0 (get appreciation-earned (map-get? equity-shares { member: tx-sender }))),
        resale-restrictions: true
      }
    )
    
    ;; Update total equity shares
    (var-set total-equity-shares (+ (var-get total-equity-shares) share-amount))
    
    ;; Add investment to treasury
    (var-set clt-treasury-balance (+ (var-get clt-treasury-balance) investment-amount))
    
    (ok share-amount)
  )
)

;; Calculate current equity value with appreciation
(define-private (calculate-current-equity-value (member principal))
  (match (map-get? equity-shares { member: member })
    equity-info
      (let (
        (initial (get initial-investment equity-info))
        (time-elapsed (- block-height (get acquisition-date equity-info)))
        (annual-blocks u52560) ;; Approximate blocks per year
        (years-elapsed (/ time-elapsed annual-blocks))
        (appreciation (* (* initial EQUITY-APPRECIATION-RATE) years-elapsed))
      )
        (/ (+ initial appreciation) u100)
      )
    u0
  )
)

;; Transfer equity shares (with CLT right of first refusal)
(define-public (initiate-equity-transfer
  (buyer principal)
  (share-amount uint)
  (transfer-price uint)
)
  (let (
    (current-shares (default-to u0 (get shares-owned (map-get? equity-shares { member: tx-sender }))))
    (current-block block-height)
  )
    (asserts! (is-active-member tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-active-member buyer) ERR-NOT-AUTHORIZED)
    (asserts! (<= share-amount current-shares) ERR-INVALID-EQUITY-AMOUNT)
    (asserts! (> transfer-price u0) ERR-INVALID-PARAMETERS)
    
    ;; CLT gets right of first refusal - simplified implementation
    ;; In practice, this would create a pending transfer that the CLT could exercise
    
    ;; Calculate CLT resale fee
    (let (
      (resale-fee (/ (* transfer-price RESALE-FEE-PERCENTAGE) u100))
      (net-transfer-amount (- transfer-price resale-fee))
    )
      ;; Update seller's equity
      (map-set equity-shares
        { member: tx-sender }
        (merge (unwrap-panic (map-get? equity-shares { member: tx-sender })) {
          shares-owned: (- current-shares share-amount)
        })
      )
      
      ;; Update buyer's equity
      (let (
        (buyer-current-shares (default-to u0 (get shares-owned (map-get? equity-shares { member: buyer }))))
      )
        (map-set equity-shares
          { member: buyer }
          {
            shares-owned: (+ buyer-current-shares share-amount),
            initial-investment: transfer-price,
            current-value: transfer-price,
            acquisition-date: current-block,
            appreciation-earned: u0,
            resale-restrictions: true
          }
        )
      )
      
      ;; Add resale fee to CLT treasury
      (var-set clt-treasury-balance (+ (var-get clt-treasury-balance) resale-fee))
      
      (ok net-transfer-amount)
    )
  )
)

;; ============================================================================
;; RESOURCE MANAGEMENT AND STEWARDSHIP FUNCTIONS
;; ============================================================================

;; Add new community resource
(define-public (add-community-resource
  (resource-id uint)
  (resource-type (string-ascii 128))
  (description (string-ascii 512))
  (location (string-ascii 256))
  (steward principal)
  (acquisition-cost uint)
)
  (let (
    (current-block block-height)
  )
    (asserts! (is-clt-admin) ERR-NOT-AUTHORIZED)
    (asserts! (is-active-member steward) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? community-resources { resource-id: resource-id })) ERR-INVALID-PARAMETERS)
    
    (map-set community-resources
      { resource-id: resource-id }
      {
        resource-type: resource-type,
        description: description,
        location: location,
        steward: steward,
        acquisition-cost: acquisition-cost,
        current-value: acquisition-cost,
        maintenance-fund: (/ (* acquisition-cost MAINTENANCE-FUND-PERCENTAGE) u100),
        usage-restrictions: "",
        created-at: current-block
      }
    )
    
    (ok resource-id)
  )
)

;; Record stewardship activities
(define-public (record-stewardship-activity
  (resource-id uint)
  (period uint)
  (maintenance-completed uint)
  (community-impact-score uint)
  (financial-stewardship uint)
)
  (let (
    (resource (unwrap! (map-get? community-resources { resource-id: resource-id }) ERR-RESOURCE-NOT-FOUND))
    (current-block block-height)
  )
    (asserts! (is-eq tx-sender (get steward resource)) ERR-NOT-AUTHORIZED)
    (asserts! (and (<= community-impact-score u100) (<= financial-stewardship u100)) ERR-INVALID-PARAMETERS)
    
    (map-set stewardship-records
      { resource-id: resource-id, period: period }
      {
        steward: tx-sender,
        maintenance-completed: maintenance-completed,
        community-impact-score: community-impact-score,
        financial-stewardship: financial-stewardship,
        compliance-status: (and (> maintenance-completed u75) 
                               (> community-impact-score u60)
                               (> financial-stewardship u80)),
        period-start: current-block,
        period-end: (+ current-block u26280) ;; 6 month periods
      }
    )
    
    ;; Update member stewardship score
    (update-stewardship-score tx-sender community-impact-score)
    
    (ok true)
  )
)

;; Update member stewardship score
(define-private (update-stewardship-score (member principal) (new-score uint))
  (match (map-get? members { member-id: member })
    member-info
      (map-set members
        { member-id: member }
        (merge member-info {
          stewardship-score: new-score,
          last-activity: block-height
        })
      )
    false
  )
)

;; ============================================================================
;; FINANCIAL MANAGEMENT FUNCTIONS
;; ============================================================================

;; Allocate funds from treasury
(define-public (allocate-funds
  (allocation-id uint)
  (allocation-type (string-ascii 64))
  (amount uint)
  (recipient principal)
  (purpose (string-ascii 256))
  (approved-by-proposal uint)
)
  (begin
    (asserts! (is-clt-admin) ERR-NOT-AUTHORIZED)
    (asserts! (<= amount (var-get clt-treasury-balance)) ERR-INSUFFICIENT-FUNDS)
    
    (map-set financial-allocations
      { allocation-id: allocation-id }
      {
        allocation-type: allocation-type,
        amount: amount,
        recipient: recipient,
        purpose: purpose,
        approved-by-proposal: approved-by-proposal,
        executed: true,
        execution-date: (some block-height)
      }
    )
    
    ;; Deduct from treasury
    (var-set clt-treasury-balance (- (var-get clt-treasury-balance) amount))
    
    (ok allocation-id)
  )
)

;; Create community program
(define-public (create-community-program
  (program-id uint)
  (program-name (string-ascii 128))
  (description (string-ascii 512))
  (coordinator principal)
  (funding-requested uint)
  (duration uint)
)
  (let (
    (current-block block-height)
    (end-date (+ current-block duration))
  )
    (asserts! (is-clt-admin) ERR-NOT-AUTHORIZED)
    (asserts! (is-active-member coordinator) ERR-NOT-AUTHORIZED)
    (asserts! (<= funding-requested (var-get clt-treasury-balance)) ERR-INSUFFICIENT-FUNDS)
    
    (map-set community-programs
      { program-id: program-id }
      {
        program-name: program-name,
        description: description,
        coordinator: coordinator,
        funding-allocated: funding-requested,
        funding-used: u0,
        participants: u0,
        start-date: current-block,
        end-date: end-date,
        impact-metrics: u0
      }
    )
    
    ;; Reserve funding
    (var-set clt-treasury-balance (- (var-get clt-treasury-balance) funding-requested))
    
    (ok program-id)
  )
)

;; ============================================================================
;; READ-ONLY FUNCTIONS
;; ============================================================================

;; Get member information
(define-read-only (get-member-info (member principal))
  (map-get? members { member-id: member })
)

;; Get proposal details
(define-read-only (get-proposal-details (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get member's vote on proposal
(define-read-only (get-member-vote (proposal-id uint) (member principal))
  (map-get? votes { proposal-id: proposal-id, voter: member })
)

;; Get equity share information
(define-read-only (get-equity-shares (member principal))
  (map-get? equity-shares { member: member })
)

;; Get community resource details
(define-read-only (get-community-resource (resource-id uint))
  (map-get? community-resources { resource-id: resource-id })
)

;; Get stewardship record
(define-read-only (get-stewardship-record (resource-id uint) (period uint))
  (map-get? stewardship-records { resource-id: resource-id, period: period })
)

;; Get CLT treasury balance
(define-read-only (get-treasury-balance)
  (var-get clt-treasury-balance)
)

;; Get total members count
(define-read-only (get-total-members)
  (var-get total-members)
)

;; Get total proposals count
(define-read-only (get-total-proposals)
  (var-get total-proposals)
)

;; Check if member is active
(define-read-only (check-member-status (member principal))
  (is-active-member member)
)

;; Calculate current equity value for member
(define-read-only (get-current-equity-value (member principal))
  (calculate-current-equity-value member)
)

;; Get CLT admin
(define-read-only (get-clt-admin)
  (var-get clt-admin)
)

;; Get community program details
(define-read-only (get-community-program (program-id uint))
  (map-get? community-programs { program-id: program-id })
)

;; Get financial allocation details
(define-read-only (get-financial-allocation (allocation-id uint))
  (map-get? financial-allocations { allocation-id: allocation-id })
)
