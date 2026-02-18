;; Words Learned vs Owl Fear Coefficient Contract
;; Measures motivation source: education or passive-aggressive bird
;; Tracks vocabulary retention and learning efficiency

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-already-exists (err u204))

;; Scaling factors for calculations
(define-constant scale-factor u10000)
(define-constant max-coefficient u10000)

;; Thresholds
(define-constant high-retention-threshold u8000) ;; 80%
(define-constant low-anxiety-threshold u2000) ;; 20%

;; Data Variables
(define-data-var total-sessions uint u0)
(define-data-var total-words-learned uint u0)
(define-data-var total-retention-tests uint u0)

;; Data Maps

;; Vocabulary session records
(define-map vocabulary-sessions
  { user: principal, session-id: uint }
  {
    timestamp: uint,
    words-learned: uint,
    session-duration: uint,
    difficulty-level: uint,
    review-words: uint,
    new-words: uint
  }
)

;; Retention test results
(define-map retention-tests
  { user: principal, test-id: uint }
  {
    timestamp: uint,
    words-tested: uint,
    words-remembered: uint,
    days-since-learning: uint,
    test-score: uint
  }
)

;; User learning profile
(define-map user-profiles
  principal
  {
    total-words-learned: uint,
    total-sessions: uint,
    total-study-time: uint,
    total-retention-tests: uint,
    average-retention-rate: uint,
    owl-fear-coefficient: uint,
    learning-efficiency: uint,
    first-session-timestamp: uint,
    last-session-timestamp: uint
  }
)

;; Session count per user
(define-map user-session-count principal uint)

;; Test count per user
(define-map user-test-count principal uint)

;; Vocabulary mastery tracking
(define-map word-mastery
  { user: principal, word-hash: (buff 32) }
  {
    times-reviewed: uint,
    times-correct: uint,
    first-seen: uint,
    last-reviewed: uint,
    mastery-level: uint
  }
)

;; User motivation metrics
(define-map motivation-metrics
  principal
  {
    intrinsic-score: uint,
    extrinsic-score: uint,
    streak-dependency: uint,
    panic-session-ratio: uint
  }
)

;; Private Functions

;; Calculate retention rate (in basis points)
(define-private (calculate-retention-rate (remembered uint) (tested uint))
  (if (is-eq tested u0)
    u0
    (/ (* remembered scale-factor) tested)
  )
)

;; Calculate learning efficiency (words per minute * retention rate)
(define-private (calculate-efficiency (words uint) (duration uint) (retention uint))
  (if (is-eq duration u0)
    u0
    (let
      (
        (words-per-minute (/ (* words u100) duration))
        (efficiency-raw (/ (* words-per-minute retention) scale-factor))
      )
      efficiency-raw
    )
  )
)

;; Calculate Owl Fear Coefficient
;; Higher coefficient = more fear-driven (extrinsic motivation)
;; Lower coefficient = more learning-driven (intrinsic motivation)
(define-private (calculate-owl-fear (retention-rate uint) (panic-ratio uint) (streak-dependency uint))
  (let
    (
      ;; High retention with low panic = low fear (good learning)
      ;; Low retention with high panic = high fear (streak anxiety)
      (fear-from-panic (* panic-ratio u3))
      (fear-from-streak (* streak-dependency u2))
      (fear-reduction (/ retention-rate u10))
      (raw-coefficient (if (> (+ fear-from-panic fear-from-streak) fear-reduction)
        (- (+ fear-from-panic fear-from-streak) fear-reduction)
        u0
      ))
    )
    (if (> raw-coefficient max-coefficient)
      max-coefficient
      raw-coefficient
    )
  )
)

;; Update user profile with new calculations
(define-private (update-user-profile-calculations (user principal))
  (let
    (
      (profile (unwrap! (map-get? user-profiles user) false))
      (motivation (default-to
        { intrinsic-score: u5000, extrinsic-score: u5000, streak-dependency: u5000, panic-session-ratio: u0 }
        (map-get? motivation-metrics user)
      ))
      (new-owl-fear (calculate-owl-fear
        (get average-retention-rate profile)
        (get panic-session-ratio motivation)
        (get streak-dependency motivation)
      ))
    )
    (map-set user-profiles user
      (merge profile { owl-fear-coefficient: new-owl-fear })
    )
  )
)

;; Public Functions

;; Record a vocabulary learning session
(define-public (record-vocabulary-session
  (timestamp uint)
  (words-learned uint)
  (session-duration uint)
  (difficulty-level uint)
  (new-words uint)
  (review-words uint)
)
  (let
    (
      (caller tx-sender)
      (session-count (default-to u0 (map-get? user-session-count caller)))
      (session-id (+ session-count u1))
      (current-profile (default-to
        {
          total-words-learned: u0,
          total-sessions: u0,
          total-study-time: u0,
          total-retention-tests: u0,
          average-retention-rate: u0,
          owl-fear-coefficient: u5000,
          learning-efficiency: u0,
          first-session-timestamp: timestamp,
          last-session-timestamp: timestamp
        }
        (map-get? user-profiles caller)
      ))
    )
    ;; Validate inputs
    (asserts! (> timestamp u0) err-invalid-input)
    (asserts! (> words-learned u0) err-invalid-input)
    (asserts! (> session-duration u0) err-invalid-input)
    (asserts! (and (>= difficulty-level u1) (<= difficulty-level u10)) err-invalid-input)
    (asserts! (is-eq words-learned (+ new-words review-words)) err-invalid-input)
    
    ;; Store session record
    (map-set vocabulary-sessions
      { user: caller, session-id: session-id }
      {
        timestamp: timestamp,
        words-learned: words-learned,
        session-duration: session-duration,
        difficulty-level: difficulty-level,
        review-words: review-words,
        new-words: new-words
      }
    )
    
    ;; Update session count
    (map-set user-session-count caller session-id)
    
    ;; Update user profile
    (map-set user-profiles caller
      {
        total-words-learned: (+ (get total-words-learned current-profile) words-learned),
        total-sessions: (+ (get total-sessions current-profile) u1),
        total-study-time: (+ (get total-study-time current-profile) session-duration),
        total-retention-tests: (get total-retention-tests current-profile),
        average-retention-rate: (get average-retention-rate current-profile),
        owl-fear-coefficient: (get owl-fear-coefficient current-profile),
        learning-efficiency: (get learning-efficiency current-profile),
        first-session-timestamp: (get first-session-timestamp current-profile),
        last-session-timestamp: timestamp
      }
    )
    
    ;; Update global statistics
    (var-set total-sessions (+ (var-get total-sessions) u1))
    (var-set total-words-learned (+ (var-get total-words-learned) words-learned))
    
    (ok session-id)
  )
)

;; Record a retention test result
(define-public (record-retention-test
  (timestamp uint)
  (words-tested uint)
  (words-remembered uint)
  (days-since-learning uint)
)
  (let
    (
      (caller tx-sender)
      (test-count (default-to u0 (map-get? user-test-count caller)))
      (test-id (+ test-count u1))
      (test-score (calculate-retention-rate words-remembered words-tested))
      (current-profile (unwrap! (map-get? user-profiles caller) err-not-found))
      (current-tests (get total-retention-tests current-profile))
      (current-avg (get average-retention-rate current-profile))
      ;; Calculate new average retention rate
      (new-avg (if (is-eq current-tests u0)
        test-score
        (/ (+ (* current-avg current-tests) test-score) (+ current-tests u1))
      ))
    )
    ;; Validate inputs
    (asserts! (> timestamp u0) err-invalid-input)
    (asserts! (> words-tested u0) err-invalid-input)
    (asserts! (<= words-remembered words-tested) err-invalid-input)
    
    ;; Store test record
    (map-set retention-tests
      { user: caller, test-id: test-id }
      {
        timestamp: timestamp,
        words-tested: words-tested,
        words-remembered: words-remembered,
        days-since-learning: days-since-learning,
        test-score: test-score
      }
    )
    
    ;; Update test count
    (map-set user-test-count caller test-id)
    
    ;; Update user profile with new retention rate
    (map-set user-profiles caller
      (merge current-profile {
        total-retention-tests: (+ current-tests u1),
        average-retention-rate: new-avg
      })
    )
    
    ;; Recalculate owl fear coefficient
    (update-user-profile-calculations caller)
    
    ;; Update global statistics
    (var-set total-retention-tests (+ (var-get total-retention-tests) u1))
    
    (ok test-id)
  )
)

;; Update motivation metrics (can be called by panic tracking contract or user)
(define-public (update-motivation-metrics
  (intrinsic-score uint)
  (extrinsic-score uint)
  (streak-dependency uint)
  (panic-ratio uint)
)
  (let
    (
      (caller tx-sender)
    )
    ;; Validate inputs (all should be in basis points, 0-10000)
    (asserts! (<= intrinsic-score scale-factor) err-invalid-input)
    (asserts! (<= extrinsic-score scale-factor) err-invalid-input)
    (asserts! (<= streak-dependency scale-factor) err-invalid-input)
    (asserts! (<= panic-ratio scale-factor) err-invalid-input)
    
    ;; Update motivation metrics
    (map-set motivation-metrics caller
      {
        intrinsic-score: intrinsic-score,
        extrinsic-score: extrinsic-score,
        streak-dependency: streak-dependency,
        panic-session-ratio: panic-ratio
      }
    )
    
    ;; Recalculate owl fear coefficient
    (update-user-profile-calculations caller)
    
    (ok true)
  )
)

;; Read-only Functions

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-profiles user))
)

;; Get session details
(define-read-only (get-session-details (user principal) (session-id uint))
  (ok (map-get? vocabulary-sessions { user: user, session-id: session-id }))
)

;; Get retention test details
(define-read-only (get-test-details (user principal) (test-id uint))
  (ok (map-get? retention-tests { user: user, test-id: test-id }))
)

;; Get motivation metrics
(define-read-only (get-motivation-metrics (user principal))
  (ok (map-get? motivation-metrics user))
)

;; Calculate and return the Owl Fear Coefficient
(define-read-only (get-owl-fear-coefficient (user principal))
  (match (map-get? user-profiles user)
    profile (ok (get owl-fear-coefficient profile))
    err-not-found
  )
)

;; Get learning efficiency score
(define-read-only (get-learning-efficiency (user principal))
  (match (map-get? user-profiles user)
    profile
      (if (and (> (get total-sessions profile) u0) (> (get total-study-time profile) u0))
        (ok (calculate-efficiency
          (get total-words-learned profile)
          (get total-study-time profile)
          (get average-retention-rate profile)
        ))
        (ok u0)
      )
    err-not-found
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-sessions: (var-get total-sessions),
    total-words-learned: (var-get total-words-learned),
    total-retention-tests: (var-get total-retention-tests)
  })
)

;; Check if user is intrinsically motivated (low owl fear)
(define-read-only (is-intrinsically-motivated (user principal))
  (match (map-get? user-profiles user)
    profile
      (ok (and
        (>= (get average-retention-rate profile) high-retention-threshold)
        (<= (get owl-fear-coefficient profile) low-anxiety-threshold)
      ))
    err-not-found
  )
)

;; Get user's session count
(define-read-only (get-user-session-count (user principal))
  (ok (default-to u0 (map-get? user-session-count user)))
)

;; Get user's test count
(define-read-only (get-user-test-count (user principal))
  (ok (default-to u0 (map-get? user-test-count user)))
)

;; title: words-learned-vs-owl-fear-coefficient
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

