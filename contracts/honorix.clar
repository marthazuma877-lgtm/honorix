;; Honorix - Blockchain Academic Honor Registry
;; Prevent credential fraud with on-chain issuance and verification
;; No cross-contract calls or trait usage

;; =============================
;; Constants and Error Codes
;; =============================
(define-constant ERR_UNAUTHORIZED u100)
(define-constant ERR_NOT_INSTITUTION u101)
(define-constant ERR_INACTIVE_INSTITUTION u102)
(define-constant ERR_ALREADY_INSTITUTION u103)
(define-constant ERR_INSTITUTION_NOT_FOUND u104)
(define-constant ERR_CREDENTIAL_NOT_FOUND u105)
(define-constant ERR_NOT_ISSUER u106)
(define-constant ERR_ALREADY_REVOKED u107)
(define-constant ERR_LIMIT_TOO_LARGE u108)

(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_REVOKED u2)

(define-constant MAX_NAME_LEN u64)
(define-constant MAX_DEGREE_LEN u64)
(define-constant MAX_FIELD_LEN u64)
(define-constant MAX_HONORS_LEN u64)
(define-constant MAX_REVOKE_REASON_LEN u128)
(define-constant MAX_PAGE u50)

;; =============================
;; Ownership
;; =============================
;; Contract owner can add/deactivate/reactivate institutions
(define-data-var owner principal tx-sender)

;; =============================
;; Data Maps and Vars
;; =============================
;; Institutions registry
(define-map institutions
  { addr: principal }
  { name: (string-ascii 64), active: bool, added-at: uint })

;; Credentials by numeric ID
(define-map credentials
  { id: uint }
  {
    student: principal,
    institution: principal,
    degree: (string-ascii 64),
    field: (string-ascii 64),
    honors: (string-ascii 64),
    issued-at: uint,
    status: uint,
    revoked-at: (optional uint),
    revoke-reason: (optional (string-ascii 128))
  })

;; Next credential id counter
(define-data-var next-cred-id uint u1)

;; Student index for pagination: (student, index) -> cred-id
(define-map student-cred-at
  { student: principal, index: uint }
  { cred-id: uint })

;; Student credential count: student -> count
(define-map student-cred-count
  { student: principal }
  { count: uint })

;; =============================
;; Private Helpers
;; =============================
(define-private (is-owner (who principal))
  (is-eq who (var-get owner)))

(define-private (assert-owner (who principal))
  (if (is-owner who)
      (ok true)
      (err ERR_UNAUTHORIZED)))

(define-private (get-institution-record (who principal))
  (map-get? institutions { addr: who }))

(define-private (is-institution? (who principal))
  (let ((rec (get-institution-record who)))
    (match rec r (get active r) false)))

(define-private (is-active-institution? (who principal))
  (let ((rec (get-institution-record who)))
    (match rec r (and (get active r) true) false)))

(define-private (assert-active-institution (who principal))
  (if (is-active-institution? who)
      (ok true)
      (err ERR_INACTIVE_INSTITUTION)))

(define-private (fetch-credential (id uint))
  (map-get? credentials { id: id }))

(define-private (assert-credential-exists (id uint))
  (let ((c (fetch-credential id)))
    (match c r (ok true) (err ERR_CREDENTIAL_NOT_FOUND))))

(define-private (assert-issuer (id uint) (caller principal))
  (let ((c (fetch-credential id)))
    (match c rec
      (if (is-eq (get institution rec) caller)
          (ok true)
          (err ERR_NOT_ISSUER))
      (err ERR_CREDENTIAL_NOT_FOUND))))

(define-private (next-id)
  (let ((n (var-get next-cred-id)))
    (begin (var-set next-cred-id (+ n u1)) n)))

(define-private (inc-student-count (student principal))
  (let (
        (current (match (map-get? student-cred-count { student: student }) rc (get count rc) u0))
        (next (+ (match (map-get? student-cred-count { student: student }) rc (get count rc) u0) u1))
       )
    (begin
      (map-set student-cred-count { student: student } { count: next })
      next)))

(define-private (get-student-count (student principal))
  (match (map-get? student-cred-count { student: student }) rc (get count rc) u0))

(define-private (push-student-id (student principal) (cred-id uint))
  (let ((count (get-student-count student))
        (index (if (is-eq count u0) u0 count)))
    ;; After inc-student-count, the index to store is (count) before increment.
    ;; We'll compute previous count = next - 1
    (let ((prev (- (inc-student-count student) u1)))
      (begin
        (map-set student-cred-at { student: student, index: prev } { cred-id: cred-id })
        true))))

;; Build a page of credential IDs for a student (implemented in get-student-credential-ids)

;; =============================
;; Admin Functions
;; =============================
(define-public (set-owner (new-owner principal))
  (if (is-eq tx-sender (var-get owner))
      (begin (var-set owner new-owner) (ok new-owner))
      (err ERR_UNAUTHORIZED)))

(define-public (add-institution (who principal) (name (string-ascii 64)))
  (if (is-owner tx-sender)
      (if (is-institution? who)
          (err ERR_ALREADY_INSTITUTION)
          (begin
            (map-set institutions { addr: who } { name: name, active: true, added-at: u0 })
            (ok true)))
      (err ERR_UNAUTHORIZED)))

(define-public (deactivate-institution (who principal))
  (if (is-owner tx-sender)
      (let ((rec (get-institution-record who)))
        (match rec r
          (begin
            (map-set institutions { addr: who } { name: (get name r), active: false, added-at: (get added-at r) })
            (ok true))
          (err ERR_INSTITUTION_NOT_FOUND)))
      (err ERR_UNAUTHORIZED)))

(define-public (reactivate-institution (who principal))
  (if (is-owner tx-sender)
      (let ((rec (get-institution-record who)))
        (match rec r
          (begin
            (map-set institutions { addr: who } { name: (get name r), active: true, added-at: (get added-at r) })
            (ok true))
          (err ERR_INSTITUTION_NOT_FOUND)))
      (err ERR_UNAUTHORIZED)))

;; =============================
;; Issuance & Maintenance
;; =============================
(define-public (issue-credential
    (student principal)
    (degree (string-ascii 64))
    (field (string-ascii 64))
    (honors (string-ascii 64))
    (issued-at uint))
  (if (is-active-institution? tx-sender)
      (let ((id (next-id)))
        (begin
          (map-set credentials { id: id }
            {
              student: student,
              institution: tx-sender,
              degree: degree,
              field: field,
              honors: honors,
              issued-at: issued-at,
              status: STATUS_ACTIVE,
              revoked-at: none,
              revoke-reason: none
            })
          (push-student-id student id)
          (ok id)))
      (err ERR_INACTIVE_INSTITUTION)))

(define-public (update-credential-honors (id uint) (new-honors (string-ascii 64)))
  (let ((c (fetch-credential id)))
    (match c rec
      (if (is-eq (get institution rec) tx-sender)
          (if (is-active-institution? tx-sender)
              (if (is-eq (get status rec) STATUS_REVOKED)
                  (err ERR_ALREADY_REVOKED)
                  (begin
                    (map-set credentials { id: id }
                      {
                        student: (get student rec),
                        institution: (get institution rec),
                        degree: (get degree rec),
                        field: (get field rec),
                        honors: new-honors,
                        issued-at: (get issued-at rec),
                        status: (get status rec),
                        revoked-at: (get revoked-at rec),
                        revoke-reason: (get revoke-reason rec)
                      })
                    (ok true)))
              (err ERR_INACTIVE_INSTITUTION))
          (err ERR_NOT_ISSUER))
      (err ERR_CREDENTIAL_NOT_FOUND))))

(define-public (revoke-credential (id uint) (reason (string-ascii 128)))
  (let ((c (fetch-credential id)))
    (match c rec
      (if (is-eq (get institution rec) tx-sender)
          (if (is-eq (get status rec) STATUS_REVOKED)
              (err ERR_ALREADY_REVOKED)
              (begin
                (map-set credentials { id: id }
                  {
                    student: (get student rec),
                    institution: (get institution rec),
                    degree: (get degree rec),
                    field: (get field rec),
                    honors: (get honors rec),
                    issued-at: (get issued-at rec),
                    status: STATUS_REVOKED,
                    revoked-at: (some u0),
                    revoke-reason: (some reason)
                  })
                (ok true)))
          (err ERR_NOT_ISSUER))
      (err ERR_CREDENTIAL_NOT_FOUND))))

;; =============================
;; Read-Only Getters
;; =============================
(define-read-only (get-owner)
  (var-get owner))

(define-read-only (get-institution (who principal))
  (map-get? institutions { addr: who }))

(define-read-only (is-institution (who principal))
  (is-institution? who))

(define-read-only (is-active-institution (who principal))
  (is-active-institution? who))

(define-read-only (get-credential (id uint))
  (fetch-credential id))

(define-read-only (verify-credential (id uint))
  (let ((c (fetch-credential id)))
    (match c rec
      { exists: true,
        valid: (is-eq (get status rec) STATUS_ACTIVE),
        status: (get status rec) }
      { exists: false,
        valid: false,
        status: u0 })))

(define-read-only (get-student-credential-count (student principal))
  (get-student-count student))

(define-read-only (get-student-credential-ids (student principal) (offset uint) (limit uint))
  (let ((total (get-student-count student))
        (entry (map-get? student-cred-at { student: student, index: offset })))
    (match entry e
      { total: total,
        offset: offset,
        returned: u1,
        ids: (list (get cred-id e)) }
      { total: total,
        offset: offset,
        returned: u0,
        ids: (list) })))

;; =============================
;; Notes
;; =============================
;; - Strings are fixed-size (string-ascii N) for predictable storage.
;; - No cross-contract calls or traits are used.
;; - Authorization rules:
;;   * Only owner manages institutions and ownership.
;;   * Only active institutions can issue credentials.
;;   * Only issuer can update honors or revoke.
;; - Pagination uses a simple index map per student.
