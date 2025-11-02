;; Blocker Alchemist Contract
;; Turns vague impediments into crisp, Jira-shaped atoms
;; This contract transforms unclear blockers into well-defined, actionable items

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u200))
(define-constant err-invalid-input (err u201))
(define-constant err-not-found (err u202))
(define-constant err-invalid-status (err u203))
(define-constant err-invalid-severity (err u204))
(define-constant err-already-resolved (err u205))

;; Blocker status constants
(define-constant status-open u0)
(define-constant status-in-progress u1)
(define-constant status-resolved u2)
(define-constant status-blocked u3)

;; Severity levels
(define-constant severity-low u0)
(define-constant severity-medium u1)
(define-constant severity-high u2)
(define-constant severity-critical u3)

;; Data Variables
(define-data-var blocker-counter uint u0)
(define-data-var total-resolved uint u0)
(define-data-var total-active uint u0)

;; Data Maps

;; Stores blocker information
(define-map blockers
  { blocker-id: uint }
  {
    creator: principal,
    raw-description: (string-ascii 500),
    transformed-description: (string-ascii 500),
    severity: uint,
    status: uint,
    created-at: uint,
    updated-at: uint,
    is-transformed: bool
  }
)

;; Maps user to their blockers
(define-map user-blockers
  { user: principal, blocker-index: uint }
  { blocker-id: uint }
)

;; Tracks blocker counts per user
(define-map user-blocker-counts
  { user: principal }
  { count: uint, resolved: uint, active: uint }
)

;; Stores resolution details
(define-map blocker-resolutions
  { blocker-id: uint }
  {
    resolved-by: principal,
    resolution-notes: (string-ascii 500),
    resolved-at: uint
  }
)

;; Tracks blocker relationships (dependencies)
(define-map blocker-dependencies
  { blocker-id: uint, dependency-id: uint }
  { is-active: bool }
)

;; Read-only functions

;; Get total blockers created
(define-read-only (get-blocker-counter)
  (ok (var-get blocker-counter))
)

;; Get total resolved blockers
(define-read-only (get-total-resolved)
  (ok (var-get total-resolved))
)

;; Get total active blockers
(define-read-only (get-total-active)
  (ok (var-get total-active))
)

;; Get blocker details by ID
(define-read-only (get-blocker (blocker-id uint))
  (ok (map-get? blockers { blocker-id: blocker-id }))
)

;; Get blocker resolution details
(define-read-only (get-resolution (blocker-id uint))
  (ok (map-get? blocker-resolutions { blocker-id: blocker-id }))
)

;; Get user's blocker statistics
(define-read-only (get-user-stats (user principal))
  (ok (default-to { count: u0, resolved: u0, active: u0 } 
                  (map-get? user-blocker-counts { user: user })))
)

;; Get user's blocker by index
(define-read-only (get-user-blocker (user principal) (index uint))
  (ok (map-get? user-blockers { user: user, blocker-index: index }))
)

;; Check if blocker exists
(define-read-only (blocker-exists (blocker-id uint))
  (ok (is-some (map-get? blockers { blocker-id: blocker-id })))
)

;; Check blocker dependency
(define-read-only (has-dependency (blocker-id uint) (dependency-id uint))
  (ok (default-to { is-active: false } 
                  (map-get? blocker-dependencies { blocker-id: blocker-id, dependency-id: dependency-id })))
)

;; Private functions

;; Validate severity level
(define-private (is-valid-severity (severity uint))
  (<= severity severity-critical)
)

;; Validate status
(define-private (is-valid-status (status uint))
  (<= status status-blocked)
)

;; Validate text is not empty
(define-private (is-valid-text (text (string-ascii 500)))
  (> (len text) u0)
)

;; Update user statistics
(define-private (update-user-stats (user principal) (is-resolved bool))
  (let
    (
      (current-stats (default-to { count: u0, resolved: u0, active: u0 } 
                                  (map-get? user-blocker-counts { user: user })))
    )
    (if is-resolved
      (map-set user-blocker-counts
        { user: user }
        {
          count: (get count current-stats),
          resolved: (+ (get resolved current-stats) u1),
          active: (- (get active current-stats) u1)
        }
      )
      (map-set user-blocker-counts
        { user: user }
        {
          count: (+ (get count current-stats) u1),
          resolved: (get resolved current-stats),
          active: (+ (get active current-stats) u1)
        }
      )
    )
  )
)

;; Public functions

;; Submit a raw blocker
(define-public (submit-blocker (description (string-ascii 500)) (severity uint))
  (let
    (
      (creator tx-sender)
      (new-blocker-id (var-get blocker-counter))
      (user-count (get count (default-to { count: u0, resolved: u0, active: u0 } 
                                          (map-get? user-blocker-counts { user: creator }))))
    )
    (asserts! (is-valid-text description) err-invalid-input)
    (asserts! (is-valid-severity severity) err-invalid-severity)
    
    ;; Create blocker
    (map-set blockers
      { blocker-id: new-blocker-id }
      {
        creator: creator,
        raw-description: description,
        transformed-description: "",
        severity: severity,
        status: status-open,
        created-at: stacks-block-height,
        updated-at: stacks-block-height,
        is-transformed: false
      }
    )
    
    ;; Map blocker to user
    (map-set user-blockers
      { user: creator, blocker-index: user-count }
      { blocker-id: new-blocker-id }
    )
    
    ;; Update statistics
    (update-user-stats creator false)
    (var-set blocker-counter (+ new-blocker-id u1))
    (var-set total-active (+ (var-get total-active) u1))
    
    (ok new-blocker-id)
  )
)

;; Transform a blocker description
(define-public (transform-blocker (blocker-id uint) (transformed-description (string-ascii 500)))
  (let
    (
      (blocker (unwrap! (map-get? blockers { blocker-id: blocker-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator blocker)) err-unauthorized)
    (asserts! (is-valid-text transformed-description) err-invalid-input)
    
    ;; Update blocker with transformation
    (map-set blockers
      { blocker-id: blocker-id }
      (merge blocker {
        transformed-description: transformed-description,
        is-transformed: true,
        updated-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Update blocker status
(define-public (update-status (blocker-id uint) (new-status uint))
  (let
    (
      (blocker (unwrap! (map-get? blockers { blocker-id: blocker-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator blocker)) err-unauthorized)
    (asserts! (is-valid-status new-status) err-invalid-status)
    (asserts! (not (is-eq (get status blocker) status-resolved)) err-already-resolved)
    
    ;; Update status
    (map-set blockers
      { blocker-id: blocker-id }
      (merge blocker {
        status: new-status,
        updated-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Resolve a blocker
(define-public (resolve-blocker (blocker-id uint) (resolution-notes (string-ascii 500)))
  (let
    (
      (blocker (unwrap! (map-get? blockers { blocker-id: blocker-id }) err-not-found))
      (creator (get creator blocker))
    )
    (asserts! (is-eq tx-sender creator) err-unauthorized)
    (asserts! (not (is-eq (get status blocker) status-resolved)) err-already-resolved)
    (asserts! (is-valid-text resolution-notes) err-invalid-input)
    
    ;; Update blocker status to resolved
    (map-set blockers
      { blocker-id: blocker-id }
      (merge blocker {
        status: status-resolved,
        updated-at: stacks-block-height
      })
    )
    
    ;; Store resolution details
    (map-set blocker-resolutions
      { blocker-id: blocker-id }
      {
        resolved-by: tx-sender,
        resolution-notes: resolution-notes,
        resolved-at: stacks-block-height
      }
    )
    
    ;; Update statistics
    (update-user-stats creator true)
    (var-set total-resolved (+ (var-get total-resolved) u1))
    (var-set total-active (- (var-get total-active) u1))
    
    (ok true)
  )
)

;; Add dependency between blockers
(define-public (add-dependency (blocker-id uint) (dependency-id uint))
  (let
    (
      (blocker (unwrap! (map-get? blockers { blocker-id: blocker-id }) err-not-found))
      (dependency (unwrap! (map-get? blockers { blocker-id: dependency-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator blocker)) err-unauthorized)
    (asserts! (not (is-eq blocker-id dependency-id)) err-invalid-input)
    
    ;; Create dependency link
    (map-set blocker-dependencies
      { blocker-id: blocker-id, dependency-id: dependency-id }
      { is-active: true }
    )
    
    (ok true)
  )
)

;; Update blocker severity
(define-public (update-severity (blocker-id uint) (new-severity uint))
  (let
    (
      (blocker (unwrap! (map-get? blockers { blocker-id: blocker-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator blocker)) err-unauthorized)
    (asserts! (is-valid-severity new-severity) err-invalid-severity)
    
    ;; Update severity
    (map-set blockers
      { blocker-id: blocker-id }
      (merge blocker {
        severity: new-severity,
        updated-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; title: blocker-alchemist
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

