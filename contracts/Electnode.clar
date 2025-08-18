;; title: Electnode
;; version: 1.0.0
;; summary: Public Internet Voting Kiosk - Secure vote tokens for public events
;; description: A decentralized voting system that issues secure vote tokens for public events

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_EVENT_NOT_FOUND (err u101))
(define-constant ERR_EVENT_ENDED (err u102))
(define-constant ERR_EVENT_NOT_STARTED (err u103))
(define-constant ERR_ALREADY_VOTED (err u104))
(define-constant ERR_INVALID_OPTION (err u105))
(define-constant ERR_EVENT_ACTIVE (err u106))
(define-constant ERR_INSUFFICIENT_TOKENS (err u107))

(define-data-var event-counter uint u0)
(define-data-var token-price uint u1000000)

(define-map events
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    creator: principal,
    start-block: uint,
    end-block: uint,
    options: (list 10 (string-ascii 50)),
    total-votes: uint,
    active: bool
  }
)

(define-map votes
  { event-id: uint, voter: principal }
  { option-index: uint, block-height: uint }
)

(define-map vote-counts
  { event-id: uint, option-index: uint }
  uint
)

(define-map voter-tokens
  principal
  uint
)

(define-map event-participants
  { event-id: uint, voter: principal }
  bool
)

(define-public (purchase-vote-tokens (amount uint))
  (let ((cost (* amount (var-get token-price))))
    (try! (stx-transfer? cost tx-sender CONTRACT_OWNER))
    (map-set voter-tokens tx-sender 
      (+ (default-to u0 (map-get? voter-tokens tx-sender)) amount))
    (ok amount)
  )
)

(define-public (create-event 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (duration-blocks uint)
  (options (list 10 (string-ascii 50)))
)
  (let 
    (
      (event-id (+ (var-get event-counter) u1))
      (start-block stacks-block-height)
      (end-block (+ stacks-block-height duration-blocks))
    )
    (map-set events event-id {
      title: title,
      description: description,
      creator: tx-sender,
      start-block: start-block,
      end-block: end-block,
      options: options,
      total-votes: u0,
      active: true
    })
    (var-set event-counter event-id)
    (ok event-id)
  )
)

(define-public (cast-vote (event-id uint) (option-index uint))
  (let 
    (
      (event-data (unwrap! (map-get? events event-id) ERR_EVENT_NOT_FOUND))
      (current-block stacks-block-height)
      (voter-token-balance (default-to u0 (map-get? voter-tokens tx-sender)))
    )
    (asserts! (>= voter-token-balance u1) ERR_INSUFFICIENT_TOKENS)
    (asserts! (get active event-data) ERR_EVENT_ENDED)
    (asserts! (>= current-block (get start-block event-data)) ERR_EVENT_NOT_STARTED)
    (asserts! (< current-block (get end-block event-data)) ERR_EVENT_ENDED)
    (asserts! (< option-index (len (get options event-data))) ERR_INVALID_OPTION)
    (asserts! (is-none (map-get? votes { event-id: event-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    
    (map-set votes { event-id: event-id, voter: tx-sender } 
      { option-index: option-index, block-height: current-block })
    
    (map-set vote-counts { event-id: event-id, option-index: option-index }
      (+ (default-to u0 (map-get? vote-counts { event-id: event-id, option-index: option-index })) u1))
    
    (map-set event-participants { event-id: event-id, voter: tx-sender } true)
    
    (map-set voter-tokens tx-sender (- voter-token-balance u1))
    
    (map-set events event-id 
      (merge event-data { total-votes: (+ (get total-votes event-data) u1) }))
    
    (ok true)
  )
)

(define-public (end-event (event-id uint))
  (let ((event-data (unwrap! (map-get? events event-id) ERR_EVENT_NOT_FOUND)))
    (asserts! (or (is-eq tx-sender (get creator event-data)) (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
    (asserts! (get active event-data) ERR_EVENT_ENDED)
    
    (map-set events event-id (merge event-data { active: false }))
    (ok true)
  )
)

(define-public (extend-event (event-id uint) (additional-blocks uint))
  (let ((event-data (unwrap! (map-get? events event-id) ERR_EVENT_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get creator event-data)) ERR_UNAUTHORIZED)
    (asserts! (get active event-data) ERR_EVENT_ENDED)
    
    (map-set events event-id 
      (merge event-data { end-block: (+ (get end-block event-data) additional-blocks) }))
    (ok true)
  )
)

(define-public (set-token-price (new-price uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set token-price new-price)
    (ok true)
  )
)

(define-read-only (get-event (event-id uint))
  (map-get? events event-id)
)

(define-read-only (get-vote (event-id uint) (voter principal))
  (map-get? votes { event-id: event-id, voter: voter })
)

(define-read-only (get-vote-count (event-id uint) (option-index uint))
  (default-to u0 (map-get? vote-counts { event-id: event-id, option-index: option-index }))
)

(define-read-only (get-voter-tokens (voter principal))
  (default-to u0 (map-get? voter-tokens voter))
)

(define-read-only (get-event-results (event-id uint))
  (let ((event-data (map-get? events event-id)))
    (match event-data
      event-info (ok {
        event: event-info,
        results: (map get-option-result (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9))
      })
      ERR_EVENT_NOT_FOUND
    )
  )
)

(define-read-only (get-current-block)
  stacks-block-height
)

(define-read-only (get-token-price)
  (var-get token-price)
)

(define-read-only (get-total-events)
  (var-get event-counter)
)

(define-read-only (has-voted (event-id uint) (voter principal))
  (is-some (map-get? votes { event-id: event-id, voter: voter }))
)

(define-read-only (is-event-active (event-id uint))
  (match (map-get? events event-id)
    event-data (and 
      (get active event-data)
      (>= stacks-block-height (get start-block event-data))
      (< stacks-block-height (get end-block event-data))
    )
    false
  )
)

(define-private (get-option-result (option-index uint))
  {
    option-index: option-index,
    votes: (default-to u0 (map-get? vote-counts { event-id: u1, option-index: option-index }))
  }
)

(define-read-only (get-event-status (event-id uint))
  (match (map-get? events event-id)
    event-data (let 
      (
        (current-block stacks-block-height)
        (start-block (get start-block event-data))
        (end-block (get end-block event-data))
        (active (get active event-data))
      )
      (ok {
        exists: true,
        active: active,
        started: (>= current-block start-block),
        ended: (or (not active) (>= current-block end-block)),
        blocks-remaining: (if (< current-block end-block) (- end-block current-block) u0)
      })
    )
    (ok { exists: false, active: false, started: false, ended: true, blocks-remaining: u0 })
  )
)