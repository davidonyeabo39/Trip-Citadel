;; Travel Insurance Protocol Smart Contract
;; A decentralized travel insurance platform that automates policy issuance, claim processing,
;; and instant payouts for travel disruptions including cancellations, delays, lost baggage,
;; medical emergencies, and trip interruptions through blockchain-based smart contracts.

;; Error codes for contract operations
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-POLICY-PARAMETERS (err u101))
(define-constant ERR-POLICY-EXPIRED (err u102))
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-DUPLICATE-CLAIM (err u104))
(define-constant ERR-INVALID-CLAIM-PARAMETERS (err u105))
(define-constant ERR-CLAIM-WINDOW-CLOSED (err u106))
(define-constant ERR-ALREADY-PROCESSED (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))
(define-constant ERR-INACTIVE-POLICY (err u109))
(define-constant ERR-INVALID-DATE-RANGE (err u110))
(define-constant ERR-POLICY-LIMIT-REACHED (err u111))
(define-constant ERR-CLAIM-LIMIT-REACHED (err u112))
(define-constant ERR-INVALID-PARAMETER (err u113))
(define-constant ERR-INVALID-STRING (err u114))

;; Financial limits and time parameters
(define-constant min-premium u100000)
(define-constant max-coverage u100000000000)
(define-constant min-trip-days u1)
(define-constant max-trip-days u365)
(define-constant claim-window-blocks u4320)
(define-constant max-policy-id u1000000)
(define-constant max-claim-id u1000000)
(define-constant blocks-per-day u144)

;; Policy lifecycle states
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-cancelled u3)
(define-constant status-claimed u4)

;; Claim processing states
(define-constant claim-pending u1)
(define-constant claim-approved u2)
(define-constant claim-rejected u3)
(define-constant claim-paid u4)

;; Coverage incident categories
(define-constant incident-cancellation u1)
(define-constant incident-flight-delay u2)
(define-constant incident-baggage-loss u3)
(define-constant incident-medical u4)
(define-constant incident-interruption u5)

;; Policy coverage tiers
(define-constant tier-basic u1)
(define-constant tier-standard u2)
(define-constant tier-premium u3)

;; Protocol state management
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var premiums-collected uint u0)
(define-data-var claims-paid uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var protocol-owner principal tx-sender)

;; Core policy storage with all policy attributes
(define-map policies
  { policy-id: uint }
  {
    holder: principal,
    premium: uint,
    coverage: uint,
    departure-block: uint,
    return-block: uint,
    destination: (string-ascii 100),
    status: uint,
    created-at: uint,
    tier: uint
  }
)

;; Claim records with full incident documentation
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    incident-type: uint,
    amount: uint,
    description: (string-ascii 500),
    evidence-hash: (string-ascii 64),
    status: uint,
    submitted-at: uint,
    processed-at: (optional uint),
    processor: (optional principal)
  }
)

;; User to policies relationship mapping
(define-map user-policies
  { holder: principal }
  { policy-ids: (list 50 uint) }
)

;; Policy to claims relationship mapping
(define-map policy-claims
  { policy-id: uint }
  { claim-ids: (list 10 uint) }
)

;; Coverage percentages by tier and incident type (basis points)
(define-map coverage-rates
  { tier: uint }
  { 
    cancellation-rate: uint,
    delay-rate: uint,
    baggage-rate: uint,
    medical-rate: uint,
    interruption-rate: uint
  }
)

;; Authorized claim processors registry
(define-map processors
  { address: principal }
  { authorized: bool }
)

;; Initialize basic tier coverage rates
(map-set coverage-rates { tier: tier-basic }
  {
    cancellation-rate: u5000,
    delay-rate: u1000,
    baggage-rate: u2000,
    medical-rate: u8000,
    interruption-rate: u4000
  }
)

;; Initialize standard tier coverage rates
(map-set coverage-rates { tier: tier-standard }
  {
    cancellation-rate: u7500,
    delay-rate: u2000,
    baggage-rate: u3000,
    medical-rate: u10000,
    interruption-rate: u6000
  }
)

;; Initialize premium tier coverage rates
(map-set coverage-rates { tier: tier-premium }
  {
    cancellation-rate: u10000,
    delay-rate: u3000,
    baggage-rate: u5000,
    medical-rate: u10000,
    interruption-rate: u8000
  }
)

;; Validates coverage amount is within acceptable range
(define-private (valid-coverage (amount uint))
  (and (>= amount min-premium) (<= amount max-coverage))
)

;; Validates policy tier selection
(define-private (valid-tier (tier uint))
  (and (>= tier tier-basic) (<= tier tier-premium))
)

;; Validates incident type for claims
(define-private (valid-incident (incident uint))
  (and (>= incident incident-cancellation) (<= incident incident-interruption))
)

;; Validates policy identifier
(define-private (valid-policy-id (id uint))
  (and (> id u0) (<= id max-policy-id))
)

;; Validates claim identifier
(define-private (valid-claim-id (id uint))
  (and (> id u0) (<= id max-claim-id))
)

;; Validates positive amount
(define-private (positive-amount (amount uint))
  (> amount u0)
)

;; Validates destination string is not empty
(define-private (valid-destination (dest (string-ascii 100)))
  (> (len dest) u0)
)

;; Validates description text is not empty
(define-private (valid-description (desc (string-ascii 500)))
  (> (len desc) u0)
)

;; Validates evidence hash format
(define-private (valid-evidence (hash (string-ascii 64)))
  (and (> (len hash) u0) (<= (len hash) u64))
)

;; Validates processor address is not contract
(define-private (valid-processor (addr principal))
  (not (is-eq addr (as-contract tx-sender)))
)

;; Calculates premium based on coverage, duration and tier
(define-private (calculate-premium (coverage uint) (days uint) (tier uint))
  (let
    (
      (base-rate (if (is-eq tier tier-basic) u50
                 (if (is-eq tier tier-standard) u75 u100)))
      (duration-factor (if (<= days u7) u100
                       (if (<= days u30) u150 u200)))
    )
    (/ (* (* coverage base-rate) duration-factor) u1000000)
  )
)

;; Validates trip dates are logical and within limits
(define-private (valid-dates (departure uint) (return uint))
  (let
    (
      (now block-height)
      (duration (- return departure))
    )
    (and
      (> departure now)
      (> return departure)
      (>= duration (* min-trip-days blocks-per-day))
      (<= duration (* max-trip-days blocks-per-day))
    )
  )
)

;; Calculates maximum claimable amount for incident type
(define-private (max-claim-amount (policy-id uint) (incident uint))
  (match (map-get? policies { policy-id: policy-id })
    policy
      (match (map-get? coverage-rates { tier: (get tier policy) })
        rates
          (let
            (
              (coverage (get coverage policy))
              (rate (if (is-eq incident incident-cancellation) (get cancellation-rate rates)
                    (if (is-eq incident incident-flight-delay) (get delay-rate rates)
                    (if (is-eq incident incident-baggage-loss) (get baggage-rate rates)
                    (if (is-eq incident incident-medical) (get medical-rate rates)
                        (get interruption-rate rates))))))
            )
            (some (/ (* coverage rate) u10000))
          )
        none
      )
    none
  )
)

;; Adds policy to user's policy collection
(define-private (add-user-policy (user principal) (policy-id uint))
  (let
    (
      (current (default-to (list) 
                 (get policy-ids (map-get? user-policies { holder: user }))))
    )
    (match (as-max-len? (append current policy-id) u50)
      updated (begin
        (map-set user-policies { holder: user } { policy-ids: updated })
        (ok true)
      )
      ERR-POLICY-LIMIT-REACHED
    )
  )
)

;; Adds claim to policy's claim collection
(define-private (add-policy-claim (policy-id uint) (claim-id uint))
  (let
    (
      (current (default-to (list) 
                 (get claim-ids (map-get? policy-claims { policy-id: policy-id }))))
    )
    (match (as-max-len? (append current claim-id) u10)
      updated (begin
        (map-set policy-claims { policy-id: policy-id } { claim-ids: updated })
        (ok true)
      )
      ERR-CLAIM-LIMIT-REACHED
    )
  )
)

;; Creates new insurance policy with premium payment
(define-public (create-policy 
  (coverage uint)
  (departure uint) 
  (return uint)
  (destination (string-ascii 100))
  (tier uint))
  (let
    (
      (policy-id (+ (var-get policy-counter) u1))
      (now block-height)
      (days (/ (- return departure) blocks-per-day))
    )
    (asserts! (valid-coverage coverage) ERR-INVALID-AMOUNT)
    (asserts! (valid-tier tier) ERR-INVALID-POLICY-PARAMETERS)
    (asserts! (valid-destination destination) ERR-INVALID-STRING)
    (asserts! (valid-dates departure return) ERR-INVALID-DATE-RANGE)
    
    (let
      (
        (premium (calculate-premium coverage days tier))
      )
      (asserts! (>= premium min-premium) ERR-INVALID-AMOUNT)
      (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
      
      (map-set policies
        { policy-id: policy-id }
        {
          holder: tx-sender,
          premium: premium,
          coverage: coverage,
          departure-block: departure,
          return-block: return,
          destination: destination,
          status: status-active,
          created-at: now,
          tier: tier
        }
      )
      
      (var-set policy-counter policy-id)
      (var-set premiums-collected (+ (var-get premiums-collected) premium))
      (var-set treasury-balance (+ (var-get treasury-balance) premium))
      (try! (add-user-policy tx-sender policy-id))
      
      (ok policy-id)
    )
  )
)

;; Submits insurance claim for policy incident
(define-public (file-claim
  (policy-id uint)
  (incident uint)
  (amount uint)
  (description (string-ascii 500))
  (evidence (string-ascii 64)))
  (let
    (
      (claim-id (+ (var-get claim-counter) u1))
      (now block-height)
    )
    (asserts! (valid-policy-id policy-id) ERR-INVALID-POLICY-PARAMETERS)
    (asserts! (valid-incident incident) ERR-INVALID-CLAIM-PARAMETERS)
    (asserts! (positive-amount amount) ERR-INVALID-AMOUNT)
    (asserts! (valid-description description) ERR-INVALID-STRING)
    (asserts! (valid-evidence evidence) ERR-INVALID-STRING)
    
    (let
      (
        (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-INVALID-POLICY-PARAMETERS))
        (max-amount (unwrap! (max-claim-amount policy-id incident) ERR-INVALID-CLAIM-PARAMETERS))
      )
      (asserts! (is-eq tx-sender (get holder policy)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status policy) status-active) ERR-INACTIVE-POLICY)
      (asserts! (<= amount max-amount) ERR-INVALID-AMOUNT)
      (asserts! (<= now (+ (get return-block policy) claim-window-blocks)) ERR-CLAIM-WINDOW-CLOSED)
      
      (map-set claims
        { claim-id: claim-id }
        {
          policy-id: policy-id,
          claimant: tx-sender,
          incident-type: incident,
          amount: amount,
          description: description,
          evidence-hash: evidence,
          status: claim-pending,
          submitted-at: now,
          processed-at: none,
          processor: none
        }
      )
      
      (var-set claim-counter claim-id)
      (try! (add-policy-claim policy-id claim-id))
      
      (ok claim-id)
    )
  )
)

;; Processes claim with approval or rejection decision
(define-public (process-claim (claim-id uint) (approve bool))
  (let
    (
      (now block-height)
      (new-status (if approve claim-approved claim-rejected))
    )
    (asserts! (valid-claim-id claim-id) ERR-INVALID-CLAIM-PARAMETERS)
    (asserts! (or 
      (is-eq tx-sender (var-get protocol-owner))
      (default-to false (get authorized (map-get? processors { address: tx-sender }))))
      ERR-UNAUTHORIZED-ACCESS)
    
    (let
      (
        (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-INVALID-CLAIM-PARAMETERS))
      )
      (asserts! (is-eq (get status claim) claim-pending) ERR-ALREADY-PROCESSED)
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          status: new-status,
          processed-at: (some now),
          processor: (some tx-sender)
        })
      )
      
      (ok approve)
    )
  )
)

;; Executes payout for approved claim
(define-public (pay-claim (claim-id uint))
  (begin
    (asserts! (valid-claim-id claim-id) ERR-INVALID-CLAIM-PARAMETERS)
    
    (let
      (
        (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-INVALID-CLAIM-PARAMETERS))
        (payout (get amount claim))
      )
      (asserts! (is-eq (get status claim) claim-approved) ERR-INVALID-CLAIM-PARAMETERS)
      (asserts! (>= (var-get treasury-balance) payout) ERR-INSUFFICIENT-FUNDS)
      
      (try! (as-contract (stx-transfer? payout tx-sender (get claimant claim))))
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim { status: claim-paid })
      )
      
      (var-set treasury-balance (- (var-get treasury-balance) payout))
      (var-set claims-paid (+ (var-get claims-paid) payout))
      
      (ok payout)
    )
  )
)

;; Automated payout for flight delay incidents
(define-public (auto-pay-delay (claim-id uint))
  (begin
    (asserts! (valid-claim-id claim-id) ERR-INVALID-CLAIM-PARAMETERS)
    
    (let
      (
        (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-INVALID-CLAIM-PARAMETERS))
        (payout (get amount claim))
      )
      (asserts! (is-eq (get incident-type claim) incident-flight-delay) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status claim) claim-pending) ERR-ALREADY-PROCESSED)
      (asserts! (>= (var-get treasury-balance) payout) ERR-INSUFFICIENT-FUNDS)
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          status: claim-paid,
          processed-at: (some block-height),
          processor: (some (as-contract tx-sender))
        })
      )
      
      (try! (as-contract (stx-transfer? payout tx-sender (get claimant claim))))
      (var-set treasury-balance (- (var-get treasury-balance) payout))
      (var-set claims-paid (+ (var-get claims-paid) payout))
      
      (ok payout)
    )
  )
)

;; Cancels policy with partial refund before trip starts
(define-public (cancel-policy (policy-id uint))
  (begin
    (asserts! (valid-policy-id policy-id) ERR-INVALID-POLICY-PARAMETERS)
    
    (let
      (
        (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-INVALID-POLICY-PARAMETERS))
        (now block-height)
        (refund (/ (get premium policy) u2))
      )
      (asserts! (is-eq tx-sender (get holder policy)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status policy) status-active) ERR-INACTIVE-POLICY)
      (asserts! (> (get departure-block policy) now) ERR-POLICY-EXPIRED)
      
      (map-set policies
        { policy-id: policy-id }
        (merge policy { status: status-cancelled })
      )
      
      (try! (as-contract (stx-transfer? refund tx-sender (get holder policy))))
      (var-set treasury-balance (- (var-get treasury-balance) refund))
      
      (ok refund)
    )
  )
)

;; Adds funds to contract treasury
(define-public (fund-treasury (amount uint))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-owner)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (positive-amount amount) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok amount)
  )
)

;; Authorizes address as claim processor
(define-public (authorize-processor (address principal))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-owner)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (valid-processor address) ERR-INVALID-PARAMETER)
    (map-set processors { address: address } { authorized: true })
    (ok true)
  )
)

;; Revokes processor authorization
(define-public (revoke-processor (address principal))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-owner)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (valid-processor address) ERR-INVALID-PARAMETER)
    (map-set processors { address: address } { authorized: false })
    (ok true)
  )
)

;; Returns complete policy information
(define-read-only (get-policy (policy-id uint))
  (if (valid-policy-id policy-id)
    (map-get? policies { policy-id: policy-id })
    none
  )
)

;; Returns complete claim information
(define-read-only (get-claim (claim-id uint))
  (if (valid-claim-id claim-id)
    (map-get? claims { claim-id: claim-id })
    none
  )
)

;; Returns all policies owned by user
(define-read-only (get-user-policies (user principal))
  (map-get? user-policies { holder: user })
)

;; Returns all claims for specific policy
(define-read-only (get-policy-claims (policy-id uint))
  (if (valid-policy-id policy-id)
    (map-get? policy-claims { policy-id: policy-id })
    none
  )
)

;; Returns protocol statistics and financial data
(define-read-only (get-stats)
  {
    total-policies: (var-get policy-counter),
    total-claims: (var-get claim-counter),
    premiums-collected: (var-get premiums-collected),
    claims-paid: (var-get claims-paid),
    treasury-balance: (var-get treasury-balance)
  }
)

;; Returns coverage rates for specified tier
(define-read-only (get-coverage-rates (tier uint))
  (if (valid-tier tier)
    (map-get? coverage-rates { tier: tier })
    none
  )
)

;; Calculates premium quote for policy parameters
(define-read-only (quote-premium (coverage uint) (departure uint) (return uint) (tier uint))
  (if (and 
        (valid-coverage coverage)
        (valid-tier tier)
        (valid-dates departure return))
    (let
      (
        (days (/ (- return departure) blocks-per-day))
      )
      (ok (calculate-premium coverage days tier))
    )
    ERR-INVALID-POLICY-PARAMETERS
  )
)

;; Checks if address is authorized processor
(define-read-only (is-processor (address principal))
  (default-to false (get authorized (map-get? processors { address: address })))
)