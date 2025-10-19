;; title: specialty-ingredient-expiration-predictor
;; version: 1.0.0
;; summary: Forecasts the exact moment expensive spices become decorative kitchen accessories
;; description: A smart contract that tracks specialty ingredient purchases, predicts their expiration
;;              based on usage patterns, and calculates the probability of actual usage before expiration.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))

;; Maximum expiration days for different ingredient types
(define-constant max-spice-days u1095) ;; 3 years
(define-constant max-herb-days u365)   ;; 1 year
(define-constant max-sauce-days u730)  ;; 2 years
(define-constant max-other-days u365)  ;; 1 year

;; data vars
(define-data-var ingredient-counter uint u0)
(define-data-var total-ingredients uint u0)
(define-data-var total-expired uint u0)

;; data maps
(define-map ingredients
  { ingredient-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    category: (string-ascii 16), ;; "spice", "herb", "sauce", "other"
    purchase-date: uint,
    cost: uint,
    expected-usage-frequency: uint, ;; times per month
    actual-usage-count: uint,
    last-used: uint,
    is-expired: bool,
    decoration-probability: uint ;; percentage 0-100
  }
)

(define-map user-stats
  { user: principal }
  {
    total-ingredients: uint,
    total-cost: uint,
    expired-ingredients: uint,
    decoration-value: uint,
    reality-gap-score: uint ;; 0-100 scale
  }
)

(define-map usage-patterns
  { ingredient-id: uint }
  {
    usage-history: (list 12 uint), ;; monthly usage counts
    prediction-accuracy: uint,
    seasonal-factor: uint
  }
)

;; public functions

;; Register a new specialty ingredient purchase
(define-public (register-ingredient 
  (name (string-ascii 64))
  (category (string-ascii 16))
  (cost uint)
  (expected-frequency uint))
  (let
    (
      (new-id (+ (var-get ingredient-counter) u1))
      (current-block stacks-block-height)
    )
    (begin
      ;; Validate inputs
      (asserts! (> (len name) u0) err-invalid-input)
      (asserts! (> cost u0) err-invalid-input)
      (asserts! (or (is-eq category "spice") 
                   (is-eq category "herb") 
                   (is-eq category "sauce") 
                   (is-eq category "other")) err-invalid-input)
      
      ;; Create ingredient record
      (map-set ingredients
        { ingredient-id: new-id }
        {
          owner: tx-sender,
          name: name,
          category: category,
          purchase-date: current-block,
          cost: cost,
          expected-usage-frequency: expected-frequency,
          actual-usage-count: u0,
          last-used: u0,
          is-expired: false,
          decoration-probability: (calculate-initial-decoration-probability expected-frequency)
        }
      )
      
      ;; Update counters
      (var-set ingredient-counter new-id)
      (var-set total-ingredients (+ (var-get total-ingredients) u1))
      
      ;; Update user stats
      (update-user-stats tx-sender cost false)
      
      (ok new-id)
    )
  )
)

;; Record ingredient usage
(define-public (record-usage (ingredient-id uint))
  (let
    (
      (ingredient (unwrap! (map-get? ingredients { ingredient-id: ingredient-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (begin
      ;; Check ownership
      (asserts! (is-eq (get owner ingredient) tx-sender) err-unauthorized)
      
      ;; Update ingredient usage
      (map-set ingredients
        { ingredient-id: ingredient-id }
        (merge ingredient {
          actual-usage-count: (+ (get actual-usage-count ingredient) u1),
          last-used: current-block,
          decoration-probability: (recalculate-decoration-probability ingredient)
        })
      )
      
      (ok true)
    )
  )
)

;; Mark ingredient as expired (decorative)
(define-public (mark-expired (ingredient-id uint))
  (let
    (
      (ingredient (unwrap! (map-get? ingredients { ingredient-id: ingredient-id }) err-not-found))
    )
    (begin
      ;; Check ownership
      (asserts! (is-eq (get owner ingredient) tx-sender) err-unauthorized)
      
      ;; Mark as expired
      (map-set ingredients
        { ingredient-id: ingredient-id }
        (merge ingredient {
          is-expired: true,
          decoration-probability: u100
        })
      )
      
      ;; Update global stats
      (var-set total-expired (+ (var-get total-expired) u1))
      
      ;; Update user stats
      (update-user-stats tx-sender (get cost ingredient) true)
      
      (ok true)
    )
  )
)

;; Update reality gap analysis
(define-public (update-reality-gap (user principal))
  (let
    (
      (user-data (default-to 
        { total-ingredients: u0, total-cost: u0, expired-ingredients: u0, 
          decoration-value: u0, reality-gap-score: u0 }
        (map-get? user-stats { user: user })
      ))
    )
    (begin
      (map-set user-stats
        { user: user }
        (merge user-data {
          reality-gap-score: (calculate-reality-gap user-data)
        })
      )
      (ok true)
    )
  )
)

;; read only functions

;; Get ingredient details
(define-read-only (get-ingredient (ingredient-id uint))
  (map-get? ingredients { ingredient-id: ingredient-id })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-stats { user: user })
)

;; Get decoration probability for an ingredient
(define-read-only (get-decoration-probability (ingredient-id uint))
  (match (map-get? ingredients { ingredient-id: ingredient-id })
    ingredient (some (get decoration-probability ingredient))
    none
  )
)

;; Get expiration prediction in blocks
(define-read-only (get-expiration-prediction (ingredient-id uint))
  (match (map-get? ingredients { ingredient-id: ingredient-id })
    ingredient 
      (let
        (
          (days-limit (get-max-days-for-category (get category ingredient)))
          (blocks-limit (* days-limit u144)) ;; ~144 blocks per day
          (purchase-block (get purchase-date ingredient))
        )
        (some (+ purchase-block blocks-limit))
      )
    none
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  {
    total-ingredients: (var-get total-ingredients),
    total-expired: (var-get total-expired),
    decoration-rate: (if (> (var-get total-ingredients) u0)
                      (/ (* (var-get total-expired) u100) (var-get total-ingredients))
                      u0)
  }
)

;; Check if ingredient is likely expired
(define-read-only (is-likely-expired (ingredient-id uint))
  (match (map-get? ingredients { ingredient-id: ingredient-id })
    ingredient
      (let
        (
          (current-block stacks-block-height)
          (expiration-block (unwrap-panic (get-expiration-prediction ingredient-id)))
        )
        (>= current-block expiration-block)
      )
    false
  )
)

;; private functions

;; Calculate initial decoration probability based on expected frequency
(define-private (calculate-initial-decoration-probability (frequency uint))
  (if (<= frequency u1) u80    ;; Very low frequency = high decoration probability
    (if (<= frequency u3) u60   ;; Low frequency
      (if (<= frequency u6) u40  ;; Medium frequency
        (if (<= frequency u12) u20 ;; High frequency
          u10))))               ;; Very high frequency
)

;; Recalculate decoration probability based on actual usage
(define-private (recalculate-decoration-probability (ingredient {owner: principal, name: (string-ascii 64), category: (string-ascii 16), purchase-date: uint, cost: uint, expected-usage-frequency: uint, actual-usage-count: uint, last-used: uint, is-expired: bool, decoration-probability: uint}))
  (let
    (
      (expected (get expected-usage-frequency ingredient))
      (actual (get actual-usage-count ingredient))
      (current-block stacks-block-height)
      (purchase-block (get purchase-date ingredient))
      (blocks-passed (- current-block purchase-block))
      (months-passed (/ blocks-passed u4320)) ;; ~30 days * 144 blocks
    )
    (if (is-eq months-passed u0)
      (get decoration-probability ingredient)
      (let
        (
          (expected-usage (* expected months-passed))
          (usage-ratio (if (> expected-usage u0)
                        (/ (* actual u100) expected-usage)
                        u0))
        )
        (if (>= usage-ratio u100) u10
          (if (>= usage-ratio u75) u25
            (if (>= usage-ratio u50) u50
              (if (>= usage-ratio u25) u75
                u95))))
      )
    )
  )
)

;; Update user statistics
(define-private (update-user-stats (user principal) (cost uint) (is-expiring bool))
  (let
    (
      (current-stats (default-to 
        { total-ingredients: u0, total-cost: u0, expired-ingredients: u0, 
          decoration-value: u0, reality-gap-score: u0 }
        (map-get? user-stats { user: user })
      ))
    )
    (map-set user-stats
      { user: user }
      {
        total-ingredients: (+ (get total-ingredients current-stats) u1),
        total-cost: (+ (get total-cost current-stats) cost),
        expired-ingredients: (if is-expiring 
                            (+ (get expired-ingredients current-stats) u1)
                            (get expired-ingredients current-stats)),
        decoration-value: (if is-expiring 
                         (+ (get decoration-value current-stats) cost)
                         (get decoration-value current-stats)),
        reality-gap-score: (get reality-gap-score current-stats)
      }
    )
  )
)

;; Calculate reality gap score
(define-private (calculate-reality-gap (stats {total-ingredients: uint, total-cost: uint, expired-ingredients: uint, decoration-value: uint, reality-gap-score: uint}))
  (if (is-eq (get total-ingredients stats) u0)
    u0
    (/ (* (get expired-ingredients stats) u100) (get total-ingredients stats))
  )
)

;; Get maximum days for ingredient category
(define-private (get-max-days-for-category (category (string-ascii 16)))
  (if (is-eq category "spice") max-spice-days
    (if (is-eq category "herb") max-herb-days
      (if (is-eq category "sauce") max-sauce-days
        max-other-days))))
