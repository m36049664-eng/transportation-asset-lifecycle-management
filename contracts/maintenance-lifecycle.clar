(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-INVALID-ASSET (err u101))
(define-constant ERR-ASSET-NOT-FOUND (err u102))
(define-constant ERR-INVALID-CONDITION (err u103))
(define-constant ERR-REPAIR-NOT-SCHEDULED (err u104))

(define-data-var next-asset-id uint u0)
(define-data-var next-repair-id uint u0)

(define-map assets
  { asset-id: uint }
  {
    owner: principal,
    asset-type: (string-ascii 50),
    purchase-date: uint,
    condition-score: uint,
    maintenance-required: bool,
    last-service-date: uint,
    active: bool
  }
)

(define-map repairs
  { repair-id: uint }
  {
    asset-id: uint,
    priority-level: uint,
    status: (string-ascii 20),
    estimated-cost: uint,
    scheduler: principal,
    completion-date: (optional uint)
  }
)

(define-map replacement-plans
  { asset-id: uint }
  {
    end-of-life-estimate: uint,
    replacement-budget: uint,
    ready-for-replacement: bool,
    alternatives-evaluated: bool
  }
)

(define-public (register-asset
  (asset-type (string-ascii 50))
  (purchase-date uint))
  (let ((asset-id (var-get next-asset-id)))
    (asserts! (> (len asset-type) u0) ERR-INVALID-ASSET)
    (asserts! (> purchase-date u0) ERR-INVALID-ASSET)
    (map-set assets
      { asset-id: asset-id }
      {
        owner: tx-sender,
        asset-type: asset-type,
        purchase-date: purchase-date,
        condition-score: u100,
        maintenance-required: false,
        last-service-date: burn-block-height,
        active: true
      }
    )
    (var-set next-asset-id (+ asset-id u1))
    (ok asset-id)
  )
)

(define-public (update-condition-score
  (asset-id uint)
  (new-score uint))
  (let ((asset (map-get? assets { asset-id: asset-id })))
    (asserts! (is-some asset) ERR-ASSET-NOT-FOUND)
    (asserts! (<= new-score u100) ERR-INVALID-CONDITION)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (let ((current-asset (unwrap! asset ERR-ASSET-NOT-FOUND)))
      (let ((maintenance-needed (< new-score u40)))
        (map-set assets
          { asset-id: asset-id }
          (merge current-asset {
            condition-score: new-score,
            maintenance-required: maintenance-needed
          })
        )
        (ok true)
      )
    )
  )
)

(define-public (schedule-repair
  (asset-id uint)
  (priority-level uint)
  (estimated-cost uint))
  (let ((repair-id (var-get next-repair-id)))
    (asserts! (is-some (map-get? assets { asset-id: asset-id })) ERR-ASSET-NOT-FOUND)
    (asserts! (and (>= priority-level u1) (<= priority-level u5)) ERR-INVALID-CONDITION)
    (map-set repairs
      { repair-id: repair-id }
      {
        asset-id: asset-id,
        priority-level: priority-level,
        status: "scheduled",
        estimated-cost: estimated-cost,
        scheduler: tx-sender,
        completion-date: none
      }
    )
    (var-set next-repair-id (+ repair-id u1))
    (ok repair-id)
  )
)

(define-public (complete-repair
  (repair-id uint)
  (asset-id uint))
  (let ((repair (map-get? repairs { repair-id: repair-id })))
    (asserts! (is-some repair) ERR-REPAIR-NOT-SCHEDULED)
    (let ((current-repair (unwrap! repair ERR-REPAIR-NOT-SCHEDULED)))
      (asserts! (is-eq (get asset-id current-repair) asset-id) ERR-ASSET-NOT-FOUND)
      (asserts! (is-eq tx-sender (get scheduler current-repair)) ERR-UNAUTHORIZED)
      (let ((asset (map-get? assets { asset-id: asset-id })))
        (let ((current-asset (unwrap! asset ERR-ASSET-NOT-FOUND)))
          (map-set repairs
            { repair-id: repair-id }
            (merge current-repair {
              status: "completed",
              completion-date: (some burn-block-height)
            })
          )
          (map-set assets
            { asset-id: asset-id }
            (merge current-asset {
              last-service-date: burn-block-height,
              maintenance-required: false
            })
          )
          (ok true)
        )
      )
    )
  )
)

(define-public (create-replacement-plan
  (asset-id uint)
  (end-of-life-estimate uint)
  (replacement-budget uint))
  (begin
    (asserts! (is-some (map-get? assets { asset-id: asset-id })) ERR-ASSET-NOT-FOUND)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set replacement-plans
      { asset-id: asset-id }
      {
        end-of-life-estimate: end-of-life-estimate,
        replacement-budget: replacement-budget,
        ready-for-replacement: false,
        alternatives-evaluated: false
      }
    )
    (ok true)
  )
)

(define-public (mark-replacement-ready (asset-id uint))
  (let ((plan (map-get? replacement-plans { asset-id: asset-id })))
    (asserts! (is-some plan) ERR-ASSET-NOT-FOUND)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (let ((current-plan (unwrap! plan ERR-ASSET-NOT-FOUND)))
      (map-set replacement-plans
        { asset-id: asset-id }
        (merge current-plan { ready-for-replacement: true })
      )
      (ok true)
    )
  )
)

(define-read-only (get-asset (asset-id uint))
  (map-get? assets { asset-id: asset-id })
)

(define-read-only (get-repair (repair-id uint))
  (map-get? repairs { repair-id: repair-id })
)

(define-read-only (get-replacement-plan (asset-id uint))
  (map-get? replacement-plans { asset-id: asset-id })
)
