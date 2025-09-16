;; Medical Equipment Sharing Smart Contract
;; Manages equipment inventory, usage scheduling, maintenance tracking, and cost sharing for small medical practices

;; Define constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-NOT-AUTHORIZED (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-EQUIPMENT-UNAVAILABLE (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))

;; Data variables
(define-data-var next-equipment-id uint u1)
(define-data-var next-reservation-id uint u1)
(define-data-var next-maintenance-id uint u1)
(define-data-var next-practice-id uint u1)

;; Define data maps
;; Medical practices
(define-map medical-practices
  { practice-id: uint }
  {
    practice-principal: principal,
    practice-name: (string-ascii 100),
    location: (string-ascii 100),
    contact-info: (string-ascii 100),
    specialization: (string-ascii 100),
    membership-date: uint,
    active: bool,
    credit-balance: uint,
    equipment-shared: uint
  }
)

;; Equipment inventory
(define-map equipment-inventory
  { equipment-id: uint }
  {
    equipment-name: (string-ascii 100),
    description: (string-ascii 300),
    category: (string-ascii 50),
    owner-practice-id: uint,
    purchase-date: uint,
    purchase-cost: uint,
    current-value: uint,
    location: (string-ascii 100),
    status: (string-ascii 30),
    availability: bool,
    usage-cost-per-hour: uint,
    maintenance-due: (optional uint),
    total-usage-hours: uint
  }
)

;; Equipment reservations
(define-map reservations
  { reservation-id: uint }
  {
    equipment-id: uint,
    requesting-practice-id: uint,
    start-time: uint,
    end-time: uint,
    duration-hours: uint,
    total-cost: uint,
    purpose: (string-ascii 200),
    status: (string-ascii 30),
    approved-by: (optional uint),
    created-date: uint,
    payment-status: (string-ascii 20)
  }
)

;; Maintenance records
(define-map maintenance-records
  { maintenance-id: uint }
  {
    equipment-id: uint,
    performed-by: uint,
    maintenance-date: uint,
    maintenance-type: (string-ascii 50),
    description: (string-ascii 300),
    cost: uint,
    next-maintenance-due: uint,
    parts-replaced: (string-ascii 200),
    technician-notes: (string-ascii 300)
  }
)

;; Cost sharing agreements
(define-map cost-sharing
  { equipment-id: uint, practice-id: uint }
  {
    contribution-amount: uint,
    contribution-date: uint,
    sharing-percentage: uint,
    agreement-type: (string-ascii 30),
    active: bool
  }
)

;; Usage history
(define-map usage-history
  { reservation-id: uint }
  {
    actual-start-time: uint,
    actual-end-time: uint,
    actual-duration: uint,
    usage-notes: (string-ascii 300),
    condition-before: (string-ascii 100),
    condition-after: (string-ascii 100),
    issues-reported: (optional (string-ascii 200)),
    satisfaction-rating: uint
  }
)

;; Equipment administrators
(define-map equipment-admins
  { admin: principal }
  {
    name: (string-ascii 50),
    role: (string-ascii 30),
    authorized: bool
  }
)

;; Public functions

;; Register equipment administrator (contract owner only)
(define-public (register-admin
    (admin principal)
    (name (string-ascii 50))
    (role (string-ascii 30)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (map-set equipment-admins
      { admin: admin }
      {
        name: name,
        role: role,
        authorized: true
      }
    )
    (ok true)
  )
)

;; Register medical practice (administrators only)
(define-public (register-practice
    (practice-principal principal)
    (practice-name (string-ascii 100))
    (location (string-ascii 100))
    (contact-info (string-ascii 100))
    (specialization (string-ascii 100)))
  (let
    (
      (practice-id (var-get next-practice-id))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    
    (map-set medical-practices
      { practice-id: practice-id }
      {
        practice-principal: practice-principal,
        practice-name: practice-name,
        location: location,
        contact-info: contact-info,
        specialization: specialization,
        membership-date: burn-block-height,
        active: true,
        credit-balance: u0,
        equipment-shared: u0
      }
    )
    
    (var-set next-practice-id (+ practice-id u1))
    (ok practice-id)
  )
)

;; Add equipment to inventory (administrators only - simplified)
(define-public (add-equipment
    (owner-practice-id uint)
    (equipment-name (string-ascii 100))
    (description (string-ascii 300))
    (category (string-ascii 50))
    (purchase-cost uint)
    (current-value uint)
    (location (string-ascii 100))
    (usage-cost-per-hour uint))
  (let
    (
      (equipment-id (var-get next-equipment-id))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
      (practice (unwrap! (map-get? medical-practices { practice-id: owner-practice-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (get active practice) ERR-INVALID-STATUS)
    
    (map-set equipment-inventory
      { equipment-id: equipment-id }
      {
        equipment-name: equipment-name,
        description: description,
        category: category,
        owner-practice-id: owner-practice-id,
        purchase-date: burn-block-height,
        purchase-cost: purchase-cost,
        current-value: current-value,
        location: location,
        status: "available",
        availability: true,
        usage-cost-per-hour: usage-cost-per-hour,
        maintenance-due: none,
        total-usage-hours: u0
      }
    )
    
    ;; Update practice equipment count
    (map-set medical-practices
      { practice-id: owner-practice-id }
      (merge practice { equipment-shared: (+ (get equipment-shared practice) u1) })
    )
    
    (var-set next-equipment-id (+ equipment-id u1))
    (ok equipment-id)
  )
)

;; Request equipment reservation (administrators only - simplified)
(define-public (request-reservation
    (equipment-id uint)
    (requesting-practice-id uint)
    (start-time uint)
    (end-time uint)
    (purpose (string-ascii 200)))
  (let
    (
      (reservation-id (var-get next-reservation-id))
      (equipment (unwrap! (map-get? equipment-inventory { equipment-id: equipment-id }) ERR-NOT-FOUND))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
      (practice (unwrap! (map-get? medical-practices { practice-id: requesting-practice-id }) ERR-NOT-FOUND))
      (duration-hours (/ (- end-time start-time) u3600))
      (total-cost (* duration-hours (get usage-cost-per-hour equipment)))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (get active practice) ERR-INVALID-STATUS)
    (asserts! (get availability equipment) ERR-EQUIPMENT-UNAVAILABLE)
    (asserts! (is-eq (get status equipment) "available") ERR-EQUIPMENT-UNAVAILABLE)
    (asserts! (> start-time burn-block-height) ERR-INVALID-STATUS)
    
    (map-set reservations
      { reservation-id: reservation-id }
      {
        equipment-id: equipment-id,
        requesting-practice-id: requesting-practice-id,
        start-time: start-time,
        end-time: end-time,
        duration-hours: duration-hours,
        total-cost: total-cost,
        purpose: purpose,
        status: "pending",
        approved-by: none,
        created-date: burn-block-height,
        payment-status: "pending"
      }
    )
    
    (var-set next-reservation-id (+ reservation-id u1))
    (ok reservation-id)
  )
)

;; Approve reservation (administrators only - simplified)
(define-public (approve-reservation (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) ERR-NOT-FOUND))
      (equipment (unwrap! (map-get? equipment-inventory { equipment-id: (get equipment-id reservation) }) ERR-NOT-FOUND))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status reservation) "pending") ERR-INVALID-STATUS)
    
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation {
        status: "approved",
        approved-by: (some u0)
      })
    )
    
    ;; Mark equipment as reserved
    (map-set equipment-inventory
      { equipment-id: (get equipment-id reservation) }
      (merge equipment { status: "reserved", availability: false })
    )
    
    (ok true)
  )
)

;; Record equipment usage (administrators only - simplified)
(define-public (record-usage
    (reservation-id uint)
    (actual-start-time uint)
    (actual-end-time uint)
    (usage-notes (string-ascii 300))
    (condition-before (string-ascii 100))
    (condition-after (string-ascii 100))
    (satisfaction-rating uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) ERR-NOT-FOUND))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
      (actual-duration (/ (- actual-end-time actual-start-time) u3600))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status reservation) "approved") ERR-INVALID-STATUS)
    (asserts! (<= satisfaction-rating u10) ERR-INVALID-STATUS)
    
    (map-set usage-history
      { reservation-id: reservation-id }
      {
        actual-start-time: actual-start-time,
        actual-end-time: actual-end-time,
        actual-duration: actual-duration,
        usage-notes: usage-notes,
        condition-before: condition-before,
        condition-after: condition-after,
        issues-reported: none,
        satisfaction-rating: satisfaction-rating
      }
    )
    
    ;; Update reservation status
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { status: "completed" })
    )
    
    ;; Update equipment status and usage hours
    (let ((equipment (unwrap! (map-get? equipment-inventory { equipment-id: (get equipment-id reservation) }) ERR-NOT-FOUND)))
      (map-set equipment-inventory
        { equipment-id: (get equipment-id reservation) }
        (merge equipment {
          status: "available",
          availability: true,
          total-usage-hours: (+ (get total-usage-hours equipment) actual-duration)
        })
      )
    )
    
    (ok true)
  )
)

;; Schedule maintenance (administrators only - simplified)
(define-public (schedule-maintenance
    (equipment-id uint)
    (maintenance-type (string-ascii 50))
    (description (string-ascii 300))
    (cost uint)
    (next-maintenance-due uint))
  (let
    (
      (maintenance-id (var-get next-maintenance-id))
      (equipment (unwrap! (map-get? equipment-inventory { equipment-id: equipment-id }) ERR-NOT-FOUND))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    
    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      {
        equipment-id: equipment-id,
        performed-by: u0,
        maintenance-date: burn-block-height,
        maintenance-type: maintenance-type,
        description: description,
        cost: cost,
        next-maintenance-due: next-maintenance-due,
        parts-replaced: "",
        technician-notes: ""
      }
    )
    
    ;; Update equipment maintenance due date
    (map-set equipment-inventory
      { equipment-id: equipment-id }
      (merge equipment { maintenance-due: (some next-maintenance-due) })
    )
    
    (var-set next-maintenance-id (+ maintenance-id u1))
    (ok maintenance-id)
  )
)

;; Create cost sharing agreement (administrators only - simplified)
(define-public (create-cost-sharing
    (equipment-id uint)
    (sharing-practice-id uint)
    (contribution-amount uint)
    (sharing-percentage uint)
    (agreement-type (string-ascii 30)))
  (let
    (
      (equipment (unwrap! (map-get? equipment-inventory { equipment-id: equipment-id }) ERR-NOT-FOUND))
      (admin-data (map-get? equipment-admins { admin: tx-sender }))
      (sharing-practice (unwrap! (map-get? medical-practices { practice-id: sharing-practice-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-some admin-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! admin-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (get active sharing-practice) ERR-INVALID-STATUS)
    (asserts! (<= sharing-percentage u100) ERR-INVALID-STATUS)
    
    (map-set cost-sharing
      { equipment-id: equipment-id, practice-id: sharing-practice-id }
      {
        contribution-amount: contribution-amount,
        contribution-date: burn-block-height,
        sharing-percentage: sharing-percentage,
        agreement-type: agreement-type,
        active: true
      }
    )
    (ok true)
  )
)

;; Read-only functions

;; Get equipment details
(define-read-only (get-equipment (equipment-id uint))
  (map-get? equipment-inventory { equipment-id: equipment-id })
)

;; Get medical practice details
(define-read-only (get-practice (practice-id uint))
  (map-get? medical-practices { practice-id: practice-id })
)

;; Get reservation details
(define-read-only (get-reservation (reservation-id uint))
  (map-get? reservations { reservation-id: reservation-id })
)

;; Get maintenance record
(define-read-only (get-maintenance (maintenance-id uint))
  (map-get? maintenance-records { maintenance-id: maintenance-id })
)

;; Get cost sharing agreement
(define-read-only (get-cost-sharing (equipment-id uint) (practice-id uint))
  (map-get? cost-sharing { equipment-id: equipment-id, practice-id: practice-id })
)

;; Get usage history
(define-read-only (get-usage (reservation-id uint))
  (map-get? usage-history { reservation-id: reservation-id })
)

;; Get next IDs
(define-read-only (get-next-equipment-id)
  (var-get next-equipment-id)
)

(define-read-only (get-next-reservation-id)
  (var-get next-reservation-id)
)

(define-read-only (get-next-maintenance-id)
  (var-get next-maintenance-id)
)

(define-read-only (get-next-practice-id)
  (var-get next-practice-id)
)


;; title: equipment-manager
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

