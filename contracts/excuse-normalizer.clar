;; Excuse Normalizer Contract
;; Transforms panic-driven patches into strategic initiatives
;; This contract normalizes raw development updates into professional, career-safe language

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-invalid-input (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-transformation (err u104))

;; Maximum length for update text
(define-constant max-update-length u500)

;; Data Variables
(define-data-var update-counter uint u0)
(define-data-var total-transformations uint u0)

;; Data Maps
;; Stores raw updates submitted by users
(define-map raw-updates
  { user: principal, update-id: uint }
  {
    raw-text: (string-ascii 500),
    transformation-type: uint,
    timestamp: uint,
    is-processed: bool
  }
)

;; Stores transformed updates
(define-map transformed-updates
  { user: principal, update-id: uint }
  {
    original-text: (string-ascii 500),
    transformed-text: (string-ascii 500),
    transformation-level: uint,
    timestamp: uint
  }
)

;; Tracks user update counts
(define-map user-update-counts
  { user: principal }
  { count: uint }
)

;; Transformation templates (type mappings)
;; 0 = minimal, 1 = moderate, 2 = strategic, 3 = executive
(define-map transformation-types
  { type-id: uint }
  { description: (string-ascii 100), severity: uint }
)

;; Read-only functions

;; Get the current update counter
(define-read-only (get-update-counter)
  (ok (var-get update-counter))
)

;; Get total transformations processed
(define-read-only (get-total-transformations)
  (ok (var-get total-transformations))
)

;; Get user's update count
(define-read-only (get-user-update-count (user principal))
  (ok (default-to { count: u0 } (map-get? user-update-counts { user: user })))
)

;; Get raw update details
(define-read-only (get-raw-update (user principal) (update-id uint))
  (ok (map-get? raw-updates { user: user, update-id: update-id }))
)

;; Get transformed update details
(define-read-only (get-transformed-update (user principal) (update-id uint))
  (ok (map-get? transformed-updates { user: user, update-id: update-id }))
)

;; Check if update exists
(define-read-only (update-exists (user principal) (update-id uint))
  (ok (is-some (map-get? raw-updates { user: user, update-id: update-id })))
)

;; Get transformation type details
(define-read-only (get-transformation-type (type-id uint))
  (ok (map-get? transformation-types { type-id: type-id }))
)

;; Private functions

;; Validate update text length
(define-private (is-valid-text (text (string-ascii 500)))
  (> (len text) u0)
)

;; Validate transformation type
(define-private (is-valid-transformation-type (type-id uint))
  (<= type-id u3)
)

;; Increment user update count
(define-private (increment-user-count (user principal))
  (let
    (
      (current-count (get count (default-to { count: u0 } (map-get? user-update-counts { user: user }))))
    )
    (map-set user-update-counts
      { user: user }
      { count: (+ current-count u1) }
    )
  )
)

;; Public functions

;; Submit a raw update for transformation
(define-public (submit-raw-update (raw-text (string-ascii 500)) (transformation-type uint))
  (let
    (
      (user tx-sender)
      (current-count (get count (default-to { count: u0 } (map-get? user-update-counts { user: user }))))
      (new-update-id current-count)
    )
    (asserts! (is-valid-text raw-text) err-invalid-input)
    (asserts! (is-valid-transformation-type transformation-type) err-invalid-input)
    
    ;; Store raw update
    (map-set raw-updates
      { user: user, update-id: new-update-id }
      {
        raw-text: raw-text,
        transformation-type: transformation-type,
        timestamp: stacks-block-height,
        is-processed: false
      }
    )
    
    ;; Increment counters
    (increment-user-count user)
    (var-set update-counter (+ (var-get update-counter) u1))
    
    (ok new-update-id)
  )
)

;; Process and transform an update
(define-public (transform-update (update-id uint) (transformed-text (string-ascii 500)))
  (let
    (
      (user tx-sender)
      (raw-update (unwrap! (map-get? raw-updates { user: user, update-id: update-id }) err-not-found))
    )
    (asserts! (is-valid-text transformed-text) err-invalid-input)
    (asserts! (not (get is-processed raw-update)) err-already-exists)
    
    ;; Store transformed update
    (map-set transformed-updates
      { user: user, update-id: update-id }
      {
        original-text: (get raw-text raw-update),
        transformed-text: transformed-text,
        transformation-level: (get transformation-type raw-update),
        timestamp: stacks-block-height
      }
    )
    
    ;; Mark raw update as processed
    (map-set raw-updates
      { user: user, update-id: update-id }
      (merge raw-update { is-processed: true })
    )
    
    ;; Increment transformation counter
    (var-set total-transformations (+ (var-get total-transformations) u1))
    
    (ok true)
  )
)

;; Submit and auto-transform in one step (simplified)
(define-public (submit-and-transform (raw-text (string-ascii 500)) (transformation-type uint) (transformed-text (string-ascii 500)))
  (let
    (
      (user tx-sender)
      (current-count (get count (default-to { count: u0 } (map-get? user-update-counts { user: user }))))
      (new-update-id current-count)
    )
    (asserts! (is-valid-text raw-text) err-invalid-input)
    (asserts! (is-valid-text transformed-text) err-invalid-input)
    (asserts! (is-valid-transformation-type transformation-type) err-invalid-input)
    
    ;; Store raw update
    (map-set raw-updates
      { user: user, update-id: new-update-id }
      {
        raw-text: raw-text,
        transformation-type: transformation-type,
        timestamp: stacks-block-height,
        is-processed: true
      }
    )
    
    ;; Store transformed update
    (map-set transformed-updates
      { user: user, update-id: new-update-id }
      {
        original-text: raw-text,
        transformed-text: transformed-text,
        transformation-level: transformation-type,
        timestamp: stacks-block-height
      }
    )
    
    ;; Increment counters
    (increment-user-count user)
    (var-set update-counter (+ (var-get update-counter) u1))
    (var-set total-transformations (+ (var-get total-transformations) u1))
    
    (ok new-update-id)
  )
)

;; Initialize transformation types (contract owner only)
(define-public (initialize-transformation-types)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
    
    (map-set transformation-types { type-id: u0 } { description: "Minimal polish - basic cleanup", severity: u1 })
    (map-set transformation-types { type-id: u1 } { description: "Moderate transformation - professional tone", severity: u2 })
    (map-set transformation-types { type-id: u2 } { description: "Strategic reframe - business value focus", severity: u3 })
    (map-set transformation-types { type-id: u3 } { description: "Executive summary - high-level impact", severity: u4 })
    
    (ok true)
  )
)

;; title: excuse-normalizer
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

