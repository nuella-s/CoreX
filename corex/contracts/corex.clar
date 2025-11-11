;; Automated Market Maker (AMM) Contract
;; A simple AMM for token swapping with liquidity pools

;; <CHANGE> Renamed error constants to consistent error-* format
(define-constant error-insufficient-liquidity (err u1200))
(define-constant error-slippage-exceeded (err u1201))
(define-constant error-invalid-amount (err u1202))
(define-constant error-pool-not-found (err u1203))
(define-constant error-insufficient-balance (err u1204))
(define-constant error-zero-liquidity (err u1205))
(define-constant error-minimum-liquidity (err u1206))

;; Constants
(define-constant minimum-liquidity u1000)
(define-constant protocol-fee-rate u30) ;; 0.3% fee

;; <CHANGE> Renamed data variables for clarity
(define-data-var next-pool-id uint u0)
(define-data-var accumulated-protocol-fees uint u0)

;; SIP-010 token trait
(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
  )
)

;; <CHANGE> Renamed data maps and fields for consistency
(define-map pool-registry
  { pool-id: uint }
  {
    token-a: principal,
    token-b: principal,
    reserve-token-a: uint,
    reserve-token-b: uint,
    total-share-supply: uint,
    created-at: uint
  }
)

(define-map provider-position-registry
  { pool-id: uint, liquidity-provider: principal }
  { share-balance: uint, last-action: uint }
)

(define-map token-pair-registry
  { token-a: principal, token-b: principal }
  { pool-id: uint }
)

;; Create a new liquidity pool
(define-public (create-pool
  (token-a <sip-010-trait>)
  (token-b <sip-010-trait>)
  (amount-token-a uint)
  (amount-token-b uint)
)
  (let
    (
      (pool-id (+ (var-get next-pool-id) u1))
      (token-a-principal (contract-of token-a))
      (token-b-principal (contract-of token-b))
      (initial-share-supply (pow (+ (* amount-token-a amount-token-b) u1) u1))
    )
    (asserts! (> amount-token-a u0) error-invalid-amount)
    (asserts! (> amount-token-b u0) error-invalid-amount)
    (asserts! (not (is-eq token-a-principal token-b-principal)) error-invalid-amount)
    (asserts! (is-none (map-get? token-pair-registry { token-a: token-a-principal, token-b: token-b-principal })) error-pool-not-found)
    (asserts! (is-none (map-get? token-pair-registry { token-a: token-b-principal, token-b: token-a-principal })) error-pool-not-found)
    
    ;; Transfer tokens from user to contract
    (try! (contract-call? token-a transfer amount-token-a tx-sender (as-contract tx-sender) none))
    (try! (contract-call? token-b transfer amount-token-b tx-sender (as-contract tx-sender) none))
    
    ;; Create pool
    (map-set pool-registry
      { pool-id: pool-id }
      {
        token-a: token-a-principal,
        token-b: token-b-principal,
        reserve-token-a: amount-token-a,
        reserve-token-b: amount-token-b,
        total-share-supply: initial-share-supply,
        created-at: block-height
      }
    )
    
    ;; Set token pair mappings
    (map-set token-pair-registry
      { token-a: token-a-principal, token-b: token-b-principal }
      { pool-id: pool-id }
    )
    
    ;; Give initial liquidity shares to creator
    (map-set provider-position-registry
      { pool-id: pool-id, liquidity-provider: tx-sender }
      { share-balance: initial-share-supply, last-action: block-height }
    )
    
    (var-set next-pool-id pool-id)
    (ok pool-id)
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity
  (pool-id uint)
  (token-a <sip-010-trait>)
  (token-b <sip-010-trait>)
  (amount-token-a uint)
  (amount-token-b uint)
  (minimum-share-amount uint)
)
  (let
    (
      (pool-data (unwrap! (map-get? pool-registry { pool-id: pool-id }) error-pool-not-found))
      (reserve-token-a (get reserve-token-a pool-data))
      (reserve-token-b (get reserve-token-b pool-data))
      (total-share-supply (get total-share-supply pool-data))
      (optimal-amount-token-b (/ (* amount-token-a reserve-token-b) reserve-token-a))
      (optimal-amount-token-a (/ (* amount-token-b reserve-token-a) reserve-token-b))
      (actual-amount-token-a (if (<= optimal-amount-token-a amount-token-a) optimal-amount-token-a amount-token-a))
      (actual-amount-token-b (if (<= optimal-amount-token-b amount-token-b) optimal-amount-token-b amount-token-b))
      (minted-share-amount (/ (* actual-amount-token-a total-share-supply) reserve-token-a))
      (provider-current-position (default-to { share-balance: u0, last-action: u0 } 
        (map-get? provider-position-registry { pool-id: pool-id, liquidity-provider: tx-sender })))
    )
    (asserts! (>= minted-share-amount minimum-share-amount) error-slippage-exceeded)
    (asserts! (> minted-share-amount u0) error-invalid-amount)
    
    ;; Transfer tokens
    (try! (contract-call? token-a transfer actual-amount-token-a tx-sender (as-contract tx-sender) none))
    (try! (contract-call? token-b transfer actual-amount-token-b tx-sender (as-contract tx-sender) none))
    
    ;; Update pool reserves and shares
    (map-set pool-registry
      { pool-id: pool-id }
      (merge pool-data {
        reserve-token-a: (+ reserve-token-a actual-amount-token-a),
        reserve-token-b: (+ reserve-token-b actual-amount-token-b),
        total-share-supply: (+ total-share-supply minted-share-amount)
      })
    )
    
    ;; Update user position
    (map-set provider-position-registry
      { pool-id: pool-id, liquidity-provider: tx-sender }
      {
        share-balance: (+ (get share-balance provider-current-position) minted-share-amount),
        last-action: block-height
      }
    )
    
    (ok { shares-minted: minted-share-amount, amount-a: actual-amount-token-a, amount-b: actual-amount-token-b })
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity
  (pool-id uint)
  (token-a <sip-010-trait>)
  (token-b <sip-010-trait>)
  (share-amount uint)
  (minimum-amount-token-a uint)
  (minimum-amount-token-b uint)
)
  (let
    (
      (pool-data (unwrap! (map-get? pool-registry { pool-id: pool-id }) error-pool-not-found))
      (provider-position (unwrap! (map-get? provider-position-registry { pool-id: pool-id, liquidity-provider: tx-sender }) error-insufficient-liquidity))
      (reserve-token-a (get reserve-token-a pool-data))
      (reserve-token-b (get reserve-token-b pool-data))
      (total-share-supply (get total-share-supply pool-data))
      (amount-token-a (/ (* share-amount reserve-token-a) total-share-supply))
      (amount-token-b (/ (* share-amount reserve-token-b) total-share-supply))
    )
    (asserts! (>= (get share-balance provider-position) share-amount) error-insufficient-liquidity)
    (asserts! (>= amount-token-a minimum-amount-token-a) error-slippage-exceeded)
    (asserts! (>= amount-token-b minimum-amount-token-b) error-slippage-exceeded)
    (asserts! (> share-amount u0) error-invalid-amount)
    
    ;; Transfer tokens back to user
    (try! (as-contract (contract-call? token-a transfer amount-token-a tx-sender tx-sender none)))
    (try! (as-contract (contract-call? token-b transfer amount-token-b tx-sender tx-sender none)))
    
    ;; Update pool reserves and shares
    (map-set pool-registry
      { pool-id: pool-id }
      (merge pool-data {
        reserve-token-a: (- reserve-token-a amount-token-a),
        reserve-token-b: (- reserve-token-b amount-token-b),
        total-share-supply: (- total-share-supply share-amount)
      })
    )
    
    ;; Update user position
    (let ((remaining-shares (- (get share-balance provider-position) share-amount)))
      (if (> remaining-shares u0)
        (map-set provider-position-registry
          { pool-id: pool-id, liquidity-provider: tx-sender }
          { share-balance: remaining-shares, last-action: block-height }
        )
        (map-delete provider-position-registry { pool-id: pool-id, liquidity-provider: tx-sender })
      )
    )
    
    (ok { amount-a: amount-token-a, amount-b: amount-token-b })
  )
)

;; Swap tokens
(define-public (swap-tokens
  (pool-id uint)
  (input-token <sip-010-trait>)
  (output-token <sip-010-trait>)
  (input-amount uint)
  (minimum-output-amount uint)
)
  (let
    (
      (pool-data (unwrap! (map-get? pool-registry { pool-id: pool-id }) error-pool-not-found))
      (input-token-principal (contract-of input-token))
      (output-token-principal (contract-of output-token))
      (swap-direction-a-to-b (is-eq input-token-principal (get token-a pool-data)))
      (input-reserve (if swap-direction-a-to-b (get reserve-token-a pool-data) (get reserve-token-b pool-data)))
      (output-reserve (if swap-direction-a-to-b (get reserve-token-b pool-data) (get reserve-token-a pool-data)))
      (fee-adjusted-input-amount (- input-amount (/ (* input-amount protocol-fee-rate) u10000)))
      (output-amount (/ (* fee-adjusted-input-amount output-reserve) (+ input-reserve fee-adjusted-input-amount)))
    )
    (asserts! (> input-amount u0) error-invalid-amount)
    (asserts! (>= output-amount minimum-output-amount) error-slippage-exceeded)
    (asserts! (< output-amount output-reserve) error-insufficient-liquidity)
    (asserts! 
      (or 
        (and (is-eq input-token-principal (get token-a pool-data)) (is-eq output-token-principal (get token-b pool-data)))
        (and (is-eq input-token-principal (get token-b pool-data)) (is-eq output-token-principal (get token-a pool-data)))
      ) 
      error-pool-not-found
    )
    
    ;; Transfer input token from user to contract
    (try! (contract-call? input-token transfer input-amount tx-sender (as-contract tx-sender) none))
    
    ;; Transfer output token from contract to user
    (try! (as-contract (contract-call? output-token transfer output-amount tx-sender tx-sender none)))
    
    ;; Update pool reserves
    (map-set pool-registry
      { pool-id: pool-id }
      (merge pool-data 
        (if swap-direction-a-to-b
          { reserve-token-a: (+ input-reserve input-amount), reserve-token-b: (- output-reserve output-amount) }
          { reserve-token-a: (- output-reserve output-amount), reserve-token-b: (+ input-reserve input-amount) }
        )
      )
    )
    
    ;; Update fee collection
    (var-set accumulated-protocol-fees (+ (var-get accumulated-protocol-fees) (- input-amount fee-adjusted-input-amount)))
    
    (ok output-amount)
  )
)

;; Calculate swap output amount
(define-read-only (get-amount-out (pool-id uint) (input-amount uint) (input-token-principal principal))
  (match (map-get? pool-registry { pool-id: pool-id })
    pool-data
      (let
        (
          (swap-direction-a-to-b (is-eq input-token-principal (get token-a pool-data)))
          (input-reserve (if swap-direction-a-to-b (get reserve-token-a pool-data) (get reserve-token-b pool-data)))
          (output-reserve (if swap-direction-a-to-b (get reserve-token-b pool-data) (get reserve-token-a pool-data)))
          (fee-adjusted-input-amount (- input-amount (/ (* input-amount protocol-fee-rate) u10000)))
        )
        (if (> input-amount u0)
          (some (/ (* fee-adjusted-input-amount output-reserve) (+ input-reserve fee-adjusted-input-amount)))
          none
        )
      )
    none
  )
)

;; Read-only functions
(define-read-only (get-pool (pool-id uint))
  (map-get? pool-registry { pool-id: pool-id })
)

(define-read-only (get-liquidity-position (pool-id uint) (liquidity-provider principal))
  (map-get? provider-position-registry { pool-id: pool-id, liquidity-provider: liquidity-provider })
)

(define-read-only (get-pool-by-tokens (token-a principal) (token-b principal))
  (match (map-get? token-pair-registry { token-a: token-a, token-b: token-b })
    pair-info (map-get? pool-registry { pool-id: (get pool-id pair-info) })
    (match (map-get? token-pair-registry { token-a: token-b, token-b: token-a })
      pair-info (map-get? pool-registry { pool-id: (get pool-id pair-info) })
      none
    )
  )
)

(define-read-only (get-pool-count)
  (var-get next-pool-id)
)

(define-read-only (get-total-fees-collected)
  (var-get accumulated-protocol-fees)
)

(define-read-only (calculate-share-value (pool-id uint) (share-amount uint))
  (match (map-get? pool-registry { pool-id: pool-id })
    pool-data
      (let
        (
          (total-share-supply (get total-share-supply pool-data))
        )
        (if (> total-share-supply u0)
          {
            amount-a: (/ (* share-amount (get reserve-token-a pool-data)) total-share-supply),
            amount-b: (/ (* share-amount (get reserve-token-b pool-data)) total-share-supply)
          }
          { amount-a: u0, amount-b: u0 }
        )
      )
    { amount-a: u0, amount-b: u0 }
  )
)