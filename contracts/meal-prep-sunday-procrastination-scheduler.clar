;; title: meal-prep-sunday-procrastination-scheduler
;; version: 1.0.0
;; summary: Optimizes grocery store trips to align with peak hunger and decision fatigue
;; description: A smart contract that analyzes meal prep procrastination patterns, schedules optimal
;;              grocery shopping times, and tracks the correlation between hunger levels and poor decisions.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-invalid-day (err u205))

;; Day of week constants (0=Sunday, 6=Saturday)
(define-constant sunday u0)
(define-constant monday u1)
(define-constant tuesday u2)
(define-constant wednesday u3)
(define-constant thursday u4)
(define-constant friday u5)
(define-constant saturday u6)

;; Hunger levels (0-100)
(define-constant hunger-low u0)
(define-constant hunger-medium u50)
(define-constant hunger-high u75)
(define-constant hunger-hangry u100)

;; Decision fatigue levels
(define-constant fatigue-fresh u0)
(define-constant fatigue-mild u25)
(define-constant fatigue-moderate u50)
(define-constant fatigue-severe u75)
(define-constant fatigue-zombie u100)

;; data vars
(define-data-var shopping-session-counter uint u0)
(define-data-var total-procrastinations uint u0)
(define-data-var total-successful-preps uint u0)

;; data maps
(define-map shopping-sessions
  { session-id: uint }
  {
    user: principal,
    planned-day: uint,
    actual-day: uint,
    planned-time: uint, ;; Hour of day (0-23)
    actual-time: uint,
    hunger-level: uint,
    fatigue-level: uint,
    budget-planned: uint,
    budget-actual: uint,
    items-planned: uint,
    items-bought: uint,
    impulse-purchases: uint,
    was-procrastinated: bool,
    procrastination-days: uint,
    satisfaction-score: uint ;; 0-100
  }
)

(define-map user-patterns
  { user: principal }
  {
    total-sessions: uint,
    procrastination-rate: uint, ;; percentage
    avg-hunger-level: uint,
    avg-fatigue-level: uint,
    avg-budget-overage: uint,
    avg-impulse-rate: uint,
    optimal-day: uint,
    optimal-time: uint,
    meal-prep-success-rate: uint,
    reality-gap-factor: uint ;; How far off planning vs reality
  }
)

(define-map weekly-schedules
  { user: principal, week: uint }
  {
    sunday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    monday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    tuesday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    wednesday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    thursday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    friday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    saturday-plan: { planned: bool, executed: bool, hunger: uint, fatigue: uint },
    week-success-score: uint
  }
)

(define-map procrastination-analytics
  { user: principal }
  {
    longest-procrastination-streak: uint,
    current-streak: uint,
    total-takeout-orders: uint,
    emergency-grocery-runs: uint,
    sunday-scaries-intensity: uint, ;; 0-100
    meal-prep-motivation: uint,     ;; 0-100
    reality-acceptance-level: uint  ;; 0-100
  }
)

;; public functions

;; Plan a grocery shopping session
(define-public (plan-shopping-session
  (planned-day uint)
  (planned-time uint)
  (budget uint)
  (planned-items uint))
  (let
    (
      (new-session-id (+ (var-get shopping-session-counter) u1))
      (current-block stacks-block-height)
    )
    (begin
      ;; Validate inputs
      (asserts! (<= planned-day u6) err-invalid-day)
      (asserts! (<= planned-time u23) err-invalid-input)
      (asserts! (> budget u0) err-invalid-input)
      (asserts! (> planned-items u0) err-invalid-input)
      
      ;; Create shopping session
      (map-set shopping-sessions
        { session-id: new-session-id }
        {
          user: tx-sender,
          planned-day: planned-day,
          actual-day: u99, ;; Not executed yet
          planned-time: planned-time,
          actual-time: u99,
          hunger-level: u0,
          fatigue-level: u0,
          budget-planned: budget,
          budget-actual: u0,
          items-planned: planned-items,
          items-bought: u0,
          impulse-purchases: u0,
          was-procrastinated: false,
          procrastination-days: u0,
          satisfaction-score: u0
        }
      )
      
      ;; Update counter
      (var-set shopping-session-counter new-session-id)
      
      (ok new-session-id)
    )
  )
)

;; Execute grocery shopping with real-time data
(define-public (execute-shopping
  (session-id uint)
  (actual-day uint)
  (actual-time uint)
  (hunger-level uint)
  (fatigue-level uint)
  (actual-budget uint)
  (items-bought uint)
  (impulse-purchases uint))
  (let
    (
      (session (unwrap! (map-get? shopping-sessions { session-id: session-id }) err-not-found))
      (procrastination-days (if (>= actual-day (get planned-day session))
                            (- actual-day (get planned-day session))
                            (+ (- u7 (get planned-day session)) actual-day)))
    )
    (begin
      ;; Check ownership
      (asserts! (is-eq (get user session) tx-sender) err-unauthorized)
      
      ;; Validate inputs
      (asserts! (<= actual-day u6) err-invalid-day)
      (asserts! (<= actual-time u23) err-invalid-input)
      (asserts! (<= hunger-level u100) err-invalid-input)
      (asserts! (<= fatigue-level u100) err-invalid-input)
      
      ;; Update session with actual data
      (map-set shopping-sessions
        { session-id: session-id }
        (merge session {
          actual-day: actual-day,
          actual-time: actual-time,
          hunger-level: hunger-level,
          fatigue-level: fatigue-level,
          budget-actual: actual-budget,
          items-bought: items-bought,
          impulse-purchases: impulse-purchases,
          was-procrastinated: (> procrastination-days u0),
          procrastination-days: procrastination-days,
          satisfaction-score: (calculate-satisfaction-score session hunger-level fatigue-level)
        })
      )
      
      ;; Update global stats
      (if (> procrastination-days u0)
        (var-set total-procrastinations (+ (var-get total-procrastinations) u1))
        (var-set total-successful-preps (+ (var-get total-successful-preps) u1))
      )
      
      ;; Update user patterns
      (update-user-patterns tx-sender session)
      
      (ok true)
    )
  )
)

;; Record weekly meal prep outcome
(define-public (record-weekly-outcome
  (week uint)
  (sunday-executed bool)
  (sunday-hunger uint)
  (sunday-fatigue uint)
  (overall-success-score uint))
  (let
    (
      (current-schedule (default-to 
        {
          sunday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          monday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          tuesday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          wednesday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          thursday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          friday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          saturday-plan: { planned: false, executed: false, hunger: u0, fatigue: u0 },
          week-success-score: u0
        }
        (map-get? weekly-schedules { user: tx-sender, week: week })
      ))
    )
    (begin
      (map-set weekly-schedules
        { user: tx-sender, week: week }
        (merge current-schedule {
          sunday-plan: { 
            planned: (get planned (get sunday-plan current-schedule)),
            executed: sunday-executed,
            hunger: sunday-hunger,
            fatigue: sunday-fatigue
          },
          week-success-score: overall-success-score
        })
      )
      (ok true)
    )
  )
)

;; Update procrastination analytics
(define-public (update-procrastination-streak
  (takeout-orders uint)
  (emergency-runs uint)
  (sunday-scaries uint)
  (motivation uint))
  (let
    (
      (current-analytics (default-to 
        {
          longest-procrastination-streak: u0,
          current-streak: u0,
          total-takeout-orders: u0,
          emergency-grocery-runs: u0,
          sunday-scaries-intensity: u0,
          meal-prep-motivation: u0,
          reality-acceptance-level: u50
        }
        (map-get? procrastination-analytics { user: tx-sender })
      ))
    )
    (begin
      (map-set procrastination-analytics
        { user: tx-sender }
        {
          longest-procrastination-streak: (max (get longest-procrastination-streak current-analytics) (get current-streak current-analytics)),
          current-streak: (get current-streak current-analytics),
          total-takeout-orders: (+ (get total-takeout-orders current-analytics) takeout-orders),
          emergency-grocery-runs: (+ (get emergency-grocery-runs current-analytics) emergency-runs),
          sunday-scaries-intensity: sunday-scaries,
          meal-prep-motivation: motivation,
          reality-acceptance-level: (calculate-reality-acceptance current-analytics)
        }
      )
      (ok true)
    )
  )
)

;; read only functions

;; Get shopping session details
(define-read-only (get-shopping-session (session-id uint))
  (map-get? shopping-sessions { session-id: session-id })
)

;; Get user patterns and optimization recommendations
(define-read-only (get-user-patterns (user principal))
  (map-get? user-patterns { user: user })
)

;; Get optimal shopping schedule for user
(define-read-only (get-optimal-schedule (user principal))
  (match (map-get? user-patterns { user: user })
    patterns
      (some {
        recommended-day: (get optimal-day patterns),
        recommended-time: (get optimal-time patterns),
        expected-hunger: (get avg-hunger-level patterns),
        expected-fatigue: (get avg-fatigue-level patterns),
        success-probability: (- u100 (get procrastination-rate patterns))
      })
    none
  )
)

;; Calculate procrastination risk for a given day/time
(define-read-only (calculate-procrastination-risk
  (user principal)
  (planned-day uint)
  (planned-time uint)
  (current-hunger uint)
  (current-fatigue uint))
  (match (map-get? user-patterns { user: user })
    patterns
      (let
        (
          (base-risk (get procrastination-rate patterns))
          (hunger-penalty (if (> current-hunger u50) u20 u0))
          (fatigue-penalty (if (> current-fatigue u50) u15 u0))
          (day-penalty (if (is-eq planned-day sunday) u0 u10)) ;; Sunday is ideal
          (time-penalty (if (< planned-time u12) u5 u10)) ;; Morning is better
        )
        (some (min u100 (+ base-risk hunger-penalty fatigue-penalty day-penalty time-penalty)))
      )
    none
  )
)

;; Get global procrastination statistics
(define-read-only (get-global-stats)
  {
    total-sessions: (var-get shopping-session-counter),
    total-procrastinations: (var-get total-procrastinations),
    total-successes: (var-get total-successful-preps),
    global-procrastination-rate: (if (> (var-get shopping-session-counter) u0)
                                  (/ (* (var-get total-procrastinations) u100) (var-get shopping-session-counter))
                                  u0)
  }
)

;; Get user's procrastination analytics
(define-read-only (get-procrastination-analytics (user principal))
  (map-get? procrastination-analytics { user: user })
)

;; Check if it's an optimal time to shop
(define-read-only (is-optimal-shopping-time
  (user principal)
  (day uint)
  (time uint)
  (hunger uint)
  (fatigue uint))
  (match (get-optimal-schedule user)
    schedule
      (and 
        (is-eq day (get recommended-day schedule))
        (<= (abs-diff time (get recommended-time schedule)) u2) ;; Within 2 hours
        (< hunger hunger-high)
        (< fatigue fatigue-severe)
      )
    false
  )
)

;; private functions

;; Calculate satisfaction score based on multiple factors
(define-private (calculate-satisfaction-score
  (session-data {user: principal, planned-day: uint, actual-day: uint, planned-time: uint, actual-time: uint, hunger-level: uint, fatigue-level: uint, budget-planned: uint, budget-actual: uint, items-planned: uint, items-bought: uint, impulse-purchases: uint, was-procrastinated: bool, procrastination-days: uint, satisfaction-score: uint})
  (hunger uint)
  (fatigue uint))
  (let
    (
      (budget-accuracy (if (> (get budget-planned session-data) u0)
                        (- u100 (min u100 (/ (* (abs-diff (get budget-actual session-data) (get budget-planned session-data)) u100) (get budget-planned session-data))))
                        u50))
      (item-accuracy (if (> (get items-planned session-data) u0)
                      (- u100 (min u100 (/ (* (abs-diff (get items-bought session-data) (get items-planned session-data)) u100) (get items-planned session-data))))
                      u50))
      (timing-bonus (if (is-eq (get actual-day session-data) (get planned-day session-data)) u20 u0))
      (hunger-penalty (/ hunger u5))
      (fatigue-penalty (/ fatigue u5))
      (impulse-penalty (* (get impulse-purchases session-data) u5))
    )
    (max u0 (- (+ (/ (+ budget-accuracy item-accuracy) u2) timing-bonus) hunger-penalty fatigue-penalty impulse-penalty))
  )
)

;; Calculate reality gap factor
(define-private (calculate-reality-gap-factor (session {user: principal, planned-day: uint, actual-day: uint, planned-time: uint, actual-time: uint, hunger-level: uint, fatigue-level: uint, budget-planned: uint, budget-actual: uint, items-planned: uint, items-bought: uint, impulse-purchases: uint, was-procrastinated: bool, procrastination-days: uint, satisfaction-score: uint}))
  (let
    (
      (plan-vs-reality-budget (if (> (get budget-planned session) u0)
                              (/ (* (abs-diff (get budget-actual session) (get budget-planned session)) u100) (get budget-planned session))
                              u0))
      (plan-vs-reality-timing (if (is-eq (get actual-day session) (get planned-day session)) u0 u50))
    )
    (min u100 (+ plan-vs-reality-budget plan-vs-reality-timing))
  )
)

;; Update user shopping patterns based on completed session
(define-private (update-user-patterns (user principal) (session {user: principal, planned-day: uint, actual-day: uint, planned-time: uint, actual-time: uint, hunger-level: uint, fatigue-level: uint, budget-planned: uint, budget-actual: uint, items-planned: uint, items-bought: uint, impulse-purchases: uint, was-procrastinated: bool, procrastination-days: uint, satisfaction-score: uint}))
  (let
    (
      (current-patterns (default-to 
        {
          total-sessions: u0,
          procrastination-rate: u50,
          avg-hunger-level: u30,
          avg-fatigue-level: u25,
          avg-budget-overage: u0,
          avg-impulse-rate: u0,
          optimal-day: sunday,
          optimal-time: u10,
          meal-prep-success-rate: u50,
          reality-gap-factor: u50
        }
        (map-get? user-patterns { user: user })
      ))
      (new-total (+ (get total-sessions current-patterns) u1))
    )
    (map-set user-patterns
      { user: user }
      {
        total-sessions: new-total,
        procrastination-rate: (calculate-moving-average 
                              (get procrastination-rate current-patterns)
                              (if (get was-procrastinated session) u100 u0)
                              new-total),
        avg-hunger-level: (calculate-moving-average 
                          (get avg-hunger-level current-patterns)
                          (get hunger-level session)
                          new-total),
        avg-fatigue-level: (calculate-moving-average 
                           (get avg-fatigue-level current-patterns)
                           (get fatigue-level session)
                           new-total),
        avg-budget-overage: (calculate-moving-average 
                            (get avg-budget-overage current-patterns)
                            (if (> (get budget-actual session) (get budget-planned session))
                              (- (get budget-actual session) (get budget-planned session))
                              u0)
                            new-total),
        avg-impulse-rate: (calculate-moving-average 
                          (get avg-impulse-rate current-patterns)
                          (get impulse-purchases session)
                          new-total),
        optimal-day: (find-optimal-day current-patterns (get actual-day session)),
        optimal-time: (find-optimal-time current-patterns (get actual-time session)),
        meal-prep-success-rate: (get meal-prep-success-rate current-patterns), ;; Updated separately
        reality-gap-factor: (calculate-reality-gap-factor session)
      }
    )
  )
)

;; Helper function for absolute difference
(define-private (abs-diff (a uint) (b uint))
  (if (>= a b) (- a b) (- b a))
)

;; Helper function for maximum
(define-private (max (a uint) (b uint))
  (if (>= a b) a b)
)

;; Helper function for minimum
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

;; Calculate moving average for metrics
(define-private (calculate-moving-average (current-avg uint) (new-value uint) (total-count uint))
  (if (is-eq total-count u1)
    new-value
    (/ (+ (* current-avg (- total-count u1)) new-value) total-count)
  )
)


;; Find optimal day based on historical success
(define-private (find-optimal-day (patterns {total-sessions: uint, procrastination-rate: uint, avg-hunger-level: uint, avg-fatigue-level: uint, avg-budget-overage: uint, avg-impulse-rate: uint, optimal-day: uint, optimal-time: uint, meal-prep-success-rate: uint, reality-gap-factor: uint}) (latest-day uint))
  ;; Simple heuristic: if latest was successful and on Sunday, prefer Sunday
  (if (is-eq latest-day sunday)
    sunday
    (get optimal-day patterns)
  )
)

;; Find optimal time based on patterns
(define-private (find-optimal-time (patterns {total-sessions: uint, procrastination-rate: uint, avg-hunger-level: uint, avg-fatigue-level: uint, avg-budget-overage: uint, avg-impulse-rate: uint, optimal-day: uint, optimal-time: uint, meal-prep-success-rate: uint, reality-gap-factor: uint}) (latest-time uint))
  ;; Prefer morning times (before noon) for better decision making
  (if (< latest-time u12)
    latest-time
    (get optimal-time patterns)
  )
)


;; Calculate reality acceptance level
(define-private (calculate-reality-acceptance (analytics {longest-procrastination-streak: uint, current-streak: uint, total-takeout-orders: uint, emergency-grocery-runs: uint, sunday-scaries-intensity: uint, meal-prep-motivation: uint, reality-acceptance-level: uint}))
  (let
    (
      (base-acceptance u50)
      (experience-bonus (min u25 (/ (get total-takeout-orders analytics) u10)))
      (scaries-penalty (/ (get sunday-scaries-intensity analytics) u4))
    )
    (max u0 (min u100 (- (+ base-acceptance experience-bonus) scaries-penalty)))
  )
)

