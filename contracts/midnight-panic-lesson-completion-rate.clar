;; Midnight Panic Lesson Completion Rate Contract
;; Tracks how often lessons happen at 11:58 PM or later
;; Analyzes user behavior patterns for streak preservation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-time (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))

;; Panic threshold: 11:58 PM = 23:58 = 1438 minutes from midnight
(define-constant panic-threshold u1438)

;; Data Variables
(define-data-var total-lessons uint u0)
(define-data-var total-panic-sessions uint u0)
(define-data-var total-users uint u0)

;; Data Maps

;; Store lesson completion records
(define-map lesson-completions
  { user: principal, lesson-id: uint }
  {
    timestamp: uint,
    minutes-from-midnight: uint,
    is-panic-session: bool,
    streak-day: uint,
    lesson-duration: uint
  }
)

;; Store user statistics
(define-map user-stats
  principal
  {
    total-lessons: uint,
    panic-sessions: uint,
    current-streak: uint,
    longest-streak: uint,
    total-study-time: uint,
    first-lesson-timestamp: uint,
    last-lesson-timestamp: uint
  }
)

;; Track lesson count per user
(define-map user-lesson-count principal uint)

;; Time distribution tracking (hour of day -> count)
(define-map hourly-distribution uint uint)

;; Daily completion tracking
(define-map daily-completions
  { user: principal, day: uint }
  bool
)

;; Private Functions

;; Calculate minutes from midnight (0-1439)
(define-private (calculate-minutes-from-midnight (timestamp uint))
  (let
    (
      (seconds-per-day u86400)
      (seconds-in-timestamp (mod timestamp seconds-per-day))
      (minutes (/ seconds-in-timestamp u60))
    )
    minutes
  )
)

;; Check if lesson is a panic session
(define-private (is-panic-session (minutes-from-midnight uint))
  (>= minutes-from-midnight panic-threshold)
)

;; Get hour from minutes
(define-private (get-hour-from-minutes (minutes uint))
  (/ minutes u60)
)

;; Update hourly distribution
(define-private (update-hourly-distribution (minutes uint))
  (let
    (
      (hour (get-hour-from-minutes minutes))
      (current-count (default-to u0 (map-get? hourly-distribution hour)))
    )
    (map-set hourly-distribution hour (+ current-count u1))
  )
)

;; Calculate panic rate percentage (returns basis points: 10000 = 100%)
(define-private (calculate-panic-rate-internal (panic-count uint) (total-count uint))
  (if (is-eq total-count u0)
    u0
    (/ (* panic-count u10000) total-count)
  )
)

;; Public Functions

;; Record a lesson completion
(define-public (record-lesson-completion (timestamp uint) (lesson-duration uint) (streak-day uint))
  (let
    (
      (caller tx-sender)
      (lesson-count (default-to u0 (map-get? user-lesson-count caller)))
      (lesson-id (+ lesson-count u1))
      (minutes (calculate-minutes-from-midnight timestamp))
      (is-panic (is-panic-session minutes))
      (current-stats (default-to
        {
          total-lessons: u0,
          panic-sessions: u0,
          current-streak: u0,
          longest-streak: u0,
          total-study-time: u0,
          first-lesson-timestamp: timestamp,
          last-lesson-timestamp: timestamp
        }
        (map-get? user-stats caller)
      ))
      (is-new-user (is-eq lesson-count u0))
    )
    ;; Validate inputs
    (asserts! (> timestamp u0) err-invalid-time)
    (asserts! (> lesson-duration u0) err-invalid-input)
    (asserts! (< minutes u1440) err-invalid-time)
    
    ;; Store lesson completion record
    (map-set lesson-completions
      { user: caller, lesson-id: lesson-id }
      {
        timestamp: timestamp,
        minutes-from-midnight: minutes,
        is-panic-session: is-panic,
        streak-day: streak-day,
        lesson-duration: lesson-duration
      }
    )
    
    ;; Update user lesson count
    (map-set user-lesson-count caller lesson-id)
    
    ;; Update user statistics
    (map-set user-stats caller
      {
        total-lessons: (+ (get total-lessons current-stats) u1),
        panic-sessions: (if is-panic (+ (get panic-sessions current-stats) u1) (get panic-sessions current-stats)),
        current-streak: streak-day,
        longest-streak: (if (> streak-day (get longest-streak current-stats)) streak-day (get longest-streak current-stats)),
        total-study-time: (+ (get total-study-time current-stats) lesson-duration),
        first-lesson-timestamp: (get first-lesson-timestamp current-stats),
        last-lesson-timestamp: timestamp
      }
    )
    
    ;; Update global statistics
    (var-set total-lessons (+ (var-get total-lessons) u1))
    (if is-panic
      (var-set total-panic-sessions (+ (var-get total-panic-sessions) u1))
      true
    )
    (if is-new-user
      (var-set total-users (+ (var-get total-users) u1))
      true
    )
    
    ;; Update hourly distribution
    (update-hourly-distribution minutes)
    
    (ok lesson-id)
  )
)

;; Read-only Functions

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats user))
)

;; Get specific lesson details
(define-read-only (get-lesson-details (user principal) (lesson-id uint))
  (ok (map-get? lesson-completions { user: user, lesson-id: lesson-id }))
)

;; Calculate user's panic rate (in basis points)
(define-read-only (calculate-user-panic-rate (user principal))
  (match (map-get? user-stats user)
    stats (ok (calculate-panic-rate-internal (get panic-sessions stats) (get total-lessons stats)))
    err-not-found
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-lessons: (var-get total-lessons),
    total-panic-sessions: (var-get total-panic-sessions),
    total-users: (var-get total-users),
    global-panic-rate: (calculate-panic-rate-internal (var-get total-panic-sessions) (var-get total-lessons))
  })
)

;; Get hourly distribution for a specific hour
(define-read-only (get-hourly-completion-count (hour uint))
  (if (< hour u24)
    (ok (default-to u0 (map-get? hourly-distribution hour)))
    err-invalid-input
  )
)

;; Check if user completed lesson on specific day
(define-read-only (has-completed-today (user principal) (day uint))
  (ok (default-to false (map-get? daily-completions { user: user, day: day })))
)

;; Get user's current lesson count
(define-read-only (get-user-lesson-count (user principal))
  (ok (default-to u0 (map-get? user-lesson-count user)))
)

;; Calculate average lesson duration for user
(define-read-only (get-average-lesson-duration (user principal))
  (match (map-get? user-stats user)
    stats
      (if (> (get total-lessons stats) u0)
        (ok (/ (get total-study-time stats) (get total-lessons stats)))
        (ok u0)
      )
    err-not-found
  )
)

;; title: midnight-panic-lesson-completion-rate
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

