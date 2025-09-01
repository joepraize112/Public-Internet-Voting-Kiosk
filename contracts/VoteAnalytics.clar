;; Vote Analytics & Insights System
;; Provides real-time analytics, trend analysis, and participation metrics for voting events

(define-constant contract-owner tx-sender)
(define-constant err-not-found (err u300))
(define-constant err-unauthorized (err u301))
(define-constant err-invalid-event (err u302))
(define-constant err-no-data (err u303))

;; Analytics data variables
(define-data-var analytics-enabled bool true)
(define-data-var total-unique-voters uint u0)
(define-data-var global-participation-rate uint u0)

;; Event analytics tracking
(define-map event-analytics
  { event-id: uint }
  {
    total-participants: uint,
    participation-rate: uint,
    peak-voting-block: uint,
    avg-voting-time: uint,
    early-voters: uint,
    late-voters: uint,
    most-popular-option: uint,
    competition-index: uint,
    last-updated: uint
  }
)

;; Hourly voting trends (using block intervals)
(define-map voting-trends
  { event-id: uint, time-interval: uint }
  {
    votes-count: uint,
    unique-voters: uint,
    timestamp: uint,
    momentum-score: uint
  }
)

;; Voter behavior patterns
(define-map voter-patterns
  { voter: principal }
  {
    total-events-participated: uint,
    avg-voting-speed: uint,
    preferred-voting-times: (list 5 uint),
    consistency-score: uint,
    influence-rating: uint,
    last-activity: uint
  }
)

;; Event comparison metrics
(define-map event-comparisons
  { event-id-1: uint, event-id-2: uint }
  {
    similarity-score: uint,
    participation-ratio: uint,
    outcome-correlation: uint,
    cross-voters: uint
  }
)

;; Engagement metrics by option
(define-map option-engagement
  { event-id: uint, option-index: uint }
  {
    vote-momentum: uint,
    supporter-diversity: uint,
    peak-support-block: uint,
    final-percentage: uint,
    engagement-score: uint
  }
)

;; Read-only analytics functions
(define-read-only (get-event-analytics (event-id uint))
  (match (map-get? event-analytics { event-id: event-id })
    analytics (ok analytics)
    (err err-not-found)
  )
)

(define-read-only (get-participation-trend (event-id uint) (time-interval uint))
  (match (map-get? voting-trends { event-id: event-id, time-interval: time-interval })
    trend (ok trend)
    (err err-not-found)
  )
)

(define-read-only (get-voter-behavior (voter principal))
  (match (map-get? voter-patterns { voter: voter })
    patterns (ok patterns)
    (err err-not-found)
  )
)

(define-read-only (compare-events (event-id-1 uint) (event-id-2 uint))
  (match (map-get? event-comparisons { event-id-1: event-id-1, event-id-2: event-id-2 })
    comparison (ok comparison)
    (match (map-get? event-comparisons { event-id-1: event-id-2, event-id-2: event-id-1 })
      alt-comparison (ok alt-comparison)
      (err err-not-found))
  )
)

(define-read-only (get-option-insights (event-id uint) (option-index uint))
  (match (map-get? option-engagement { event-id: event-id, option-index: option-index })
    insights (ok insights)
    (err err-not-found)
  )
)

(define-read-only (get-global-stats)
  (ok {
    total-unique-voters: (var-get total-unique-voters),
    global-participation-rate: (var-get global-participation-rate),
    analytics-enabled: (var-get analytics-enabled)
  })
)

;; Public analytics update functions
(define-public (record-vote-analytics (event-id uint) (voter principal) (option-index uint))
  (let 
    ((current-block stacks-block-height)
     (time-interval (/ current-block u100)) ;; Group by 100-block intervals
     (current-analytics (default-to default-analytics (map-get? event-analytics { event-id: event-id })))
     (current-trends (default-to default-trends (map-get? voting-trends { event-id: event-id, time-interval: time-interval })))
     (voter-stats (default-to default-voter-pattern (map-get? voter-patterns { voter: voter }))))
    
    (asserts! (var-get analytics-enabled) (ok false))
    
    ;; Update event analytics
    (map-set event-analytics { event-id: event-id }
      (merge current-analytics {
        total-participants: (+ (get total-participants current-analytics) u1),
        peak-voting-block: (if (> current-block (get peak-voting-block current-analytics)) current-block (get peak-voting-block current-analytics)),
        last-updated: current-block
      }))
    
    ;; Update voting trends
    (map-set voting-trends { event-id: event-id, time-interval: time-interval }
      (merge current-trends {
        votes-count: (+ (get votes-count current-trends) u1),
        unique-voters: (+ (get unique-voters current-trends) u1),
        timestamp: current-block,
        momentum-score: (calculate-momentum (get votes-count current-trends))
      }))
    
    ;; Update voter patterns
    (map-set voter-patterns { voter: voter }
      (merge voter-stats {
        total-events-participated: (+ (get total-events-participated voter-stats) u1),
        last-activity: current-block,
        consistency-score: (calculate-consistency-score (get total-events-participated voter-stats))
      }))
    
    ;; Update option engagement
    (update-option-engagement event-id option-index current-block)
    
    (ok true)
  )
)

(define-public (calculate-event-insights (event-id uint) (total-eligible-voters uint))
  (let 
    ((analytics (default-to default-analytics (map-get? event-analytics { event-id: event-id })))
     (participation-rate (if (> total-eligible-voters u0) 
                          (/ (* (get total-participants analytics) u100) total-eligible-voters) 
                          u0))
     (competition-index (calculate-competition-index event-id)))
    
    (asserts! (var-get analytics-enabled) (ok false))
    
    (map-set event-analytics { event-id: event-id }
      (merge analytics {
        participation-rate: participation-rate,
        competition-index: competition-index,
        last-updated: stacks-block-height
      }))
    
    (ok true)
  )
)

(define-public (generate-event-comparison (event-id-1 uint) (event-id-2 uint))
  (let 
    ((analytics-1 (map-get? event-analytics { event-id: event-id-1 }))
     (analytics-2 (map-get? event-analytics { event-id: event-id-2 })))
    
    (asserts! (and (is-some analytics-1) (is-some analytics-2)) err-invalid-event)
    
    (let 
      ((participation-ratio (/ (* (get total-participants (unwrap-panic analytics-1)) u100) 
                             (max (get total-participants (unwrap-panic analytics-2)) u1)))
       (similarity-score (calculate-similarity-score event-id-1 event-id-2)))
      
      (map-set event-comparisons { event-id-1: event-id-1, event-id-2: event-id-2 }
        {
          similarity-score: similarity-score,
          participation-ratio: participation-ratio,
          outcome-correlation: (calculate-outcome-correlation event-id-1 event-id-2),
          cross-voters: (count-cross-voters event-id-1 event-id-2)
        })
      
      (ok true)
    )
  )
)

(define-public (toggle-analytics (enabled bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
    (var-set analytics-enabled enabled)
    (ok enabled)
  )
)

;; Private helper functions
(define-private (calculate-momentum (vote-count uint))
  (if (< vote-count u5) u1
    (if (< vote-count u20) u3
      (if (< vote-count u50) u5
        u8)))
)

(define-private (calculate-consistency-score (participation-count uint))
  (if (< participation-count u3) u1
    (if (< participation-count u10) u3
      (if (< participation-count u25) u6
        u10)))
)

(define-private (calculate-competition-index (event-id uint))
  ;; Simplified competition calculation based on vote distribution
  (let ((option-1-votes (get-option-votes event-id u0))
        (option-2-votes (get-option-votes event-id u1)))
    (if (and (> option-1-votes u0) (> option-2-votes u0))
      (/ (min option-1-votes option-2-votes) (max option-1-votes option-2-votes))
      u0))
)

(define-private (calculate-similarity-score (event-id-1 uint) (event-id-2 uint))
  ;; Simplified similarity calculation
  (let ((analytics-1 (unwrap-panic (map-get? event-analytics { event-id: event-id-1 })))
        (analytics-2 (unwrap-panic (map-get? event-analytics { event-id: event-id-2 }))))
    (/ (+ (get participation-rate analytics-1) (get participation-rate analytics-2)) u2))
)

(define-private (calculate-outcome-correlation (event-id-1 uint) (event-id-2 uint))
  ;; Simplified correlation calculation
  u50 ;; Default moderate correlation
)

(define-private (count-cross-voters (event-id-1 uint) (event-id-2 uint))
  ;; Simplified cross-voter counting
  u0 ;; Would need external voter data
)

(define-private (update-option-engagement (event-id uint) (option-index uint) (current-block uint))
  (let ((current-engagement (default-to default-option-engagement 
                              (map-get? option-engagement { event-id: event-id, option-index: option-index }))))
    (map-set option-engagement { event-id: event-id, option-index: option-index }
      (merge current-engagement {
        vote-momentum: (+ (get vote-momentum current-engagement) u1),
        peak-support-block: current-block,
        engagement-score: (calculate-engagement-score (get vote-momentum current-engagement))
      }))
  )
)

(define-private (calculate-engagement-score (momentum uint))
  (if (< momentum u5) u2
    (if (< momentum u15) u5
      (if (< momentum u30) u8
        u10)))
)

(define-private (get-option-votes (event-id uint) (option-index uint))
  ;; This would integrate with main contract to get actual vote counts
  u0 ;; Simplified for demo
)

(define-private (max (a uint) (b uint))
  (if (> a b) a b)
)

(define-private (min (a uint) (b uint))
  (if (< a b) a b)
)

;; Default values for maps
(define-constant default-analytics {
  total-participants: u0,
  participation-rate: u0,
  peak-voting-block: u0,
  avg-voting-time: u0,
  early-voters: u0,
  late-voters: u0,
  most-popular-option: u0,
  competition-index: u0,
  last-updated: u0
})

(define-constant default-trends {
  votes-count: u0,
  unique-voters: u0,
  timestamp: u0,
  momentum-score: u0
})

(define-constant default-voter-pattern {
  total-events-participated: u0,
  avg-voting-speed: u0,
  preferred-voting-times: (list u0 u0 u0 u0 u0),
  consistency-score: u0,
  influence-rating: u0,
  last-activity: u0
})

(define-constant default-option-engagement {
  vote-momentum: u0,
  supporter-diversity: u0,
  peak-support-block: u0,
  final-percentage: u0,
  engagement-score: u0
})
