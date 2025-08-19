;; Cybersecurity Training Core Contract
;; Manages employee registration, course assignments, and training progress

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-EMPLOYEE-NOT-FOUND (err u101))
(define-constant ERR-COURSE-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-INPUT (err u104))
(define-constant ERR-TRAINING-NOT-ASSIGNED (err u105))
(define-constant ERR-ALREADY-COMPLETED (err u106))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map employees
  { employee-id: uint }
  {
    wallet-address: principal,
    department: (string-ascii 50),
    role: (string-ascii 50),
    hire-date: uint,
    security-clearance: uint,
    is-active: bool
  }
)

(define-map courses
  { course-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    duration-hours: uint,
    required-for-roles: (list 10 (string-ascii 50)),
    expiration-months: uint,
    is-active: bool
  }
)

(define-map training-assignments
  { employee-id: uint, course-id: uint }
  {
    assigned-date: uint,
    due-date: uint,
    status: (string-ascii 20),
    assigned-by: principal
  }
)

(define-map training-completions
  { employee-id: uint, course-id: uint }
  {
    completion-date: uint,
    score: uint,
    time-spent-hours: uint,
    completed-by: principal
  }
)

;; Counters
(define-data-var employee-counter uint u0)
(define-data-var course-counter uint u0)

;; Admin functions
(define-public (register-employee
  (wallet-address principal)
  (department (string-ascii 50))
  (role (string-ascii 50))
  (hire-date uint)
  (security-clearance uint))
  (let ((employee-id (+ (var-get employee-counter) u1)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> (len department) u0) ERR-INVALID-INPUT)
    (asserts! (> (len role) u0) ERR-INVALID-INPUT)
    (asserts! (< security-clearance u6) ERR-INVALID-INPUT)

    (map-set employees
      { employee-id: employee-id }
      {
        wallet-address: wallet-address,
        department: department,
        role: role,
        hire-date: hire-date,
        security-clearance: security-clearance,
        is-active: true
      }
    )
    (var-set employee-counter employee-id)
    (ok employee-id)
  )
)

(define-public (create-course
  (title (string-ascii 100))
  (description (string-ascii 500))
  (duration-hours uint)
  (required-for-roles (list 10 (string-ascii 50)))
  (expiration-months uint))
  (let ((course-id (+ (var-get course-counter) u1)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> duration-hours u0) ERR-INVALID-INPUT)
    (asserts! (> expiration-months u0) ERR-INVALID-INPUT)

    (map-set courses
      { course-id: course-id }
      {
        title: title,
        description: description,
        duration-hours: duration-hours,
        required-for-roles: required-for-roles,
        expiration-months: expiration-months,
        is-active: true
      }
    )
    (var-set course-counter course-id)
    (ok course-id)
  )
)

(define-public (assign-training
  (employee-id uint)
  (course-id uint)
  (due-date uint))
  (let ((employee-data (map-get? employees { employee-id: employee-id }))
        (course-data (map-get? courses { course-id: course-id })))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-some employee-data) ERR-EMPLOYEE-NOT-FOUND)
    (asserts! (is-some course-data) ERR-COURSE-NOT-FOUND)
    (asserts! (> due-date block-height) ERR-INVALID-INPUT)

    (match (map-get? training-assignments { employee-id: employee-id, course-id: course-id })
      existing-assignment ERR-ALREADY-EXISTS
      (begin
        (map-set training-assignments
          { employee-id: employee-id, course-id: course-id }
          {
            assigned-date: block-height,
            due-date: due-date,
            status: "assigned",
            assigned-by: tx-sender
          }
        )
        (ok true)
      )
    )
  )
)

(define-public (complete-training
  (employee-id uint)
  (course-id uint)
  (score uint)
  (time-spent-hours uint))
  (let ((assignment (map-get? training-assignments { employee-id: employee-id, course-id: course-id }))
        (employee-data (map-get? employees { employee-id: employee-id })))
    (asserts! (is-some assignment) ERR-TRAINING-NOT-ASSIGNED)
    (asserts! (is-some employee-data) ERR-EMPLOYEE-NOT-FOUND)
    (asserts! (<= score u100) ERR-INVALID-INPUT)
    (asserts! (> time-spent-hours u0) ERR-INVALID-INPUT)

    ;; Check if employee is completing their own training or admin is doing it
    (asserts! (or
      (is-eq tx-sender (get wallet-address (unwrap-panic employee-data)))
      (is-eq tx-sender CONTRACT-OWNER)
    ) ERR-NOT-AUTHORIZED)

    ;; Check if already completed
    (match (map-get? training-completions { employee-id: employee-id, course-id: course-id })
      existing-completion ERR-ALREADY-COMPLETED
      (begin
        ;; Update assignment status
        (map-set training-assignments
          { employee-id: employee-id, course-id: course-id }
          (merge (unwrap-panic assignment) { status: "completed" })
        )

        ;; Record completion
        (map-set training-completions
          { employee-id: employee-id, course-id: course-id }
          {
            completion-date: block-height,
            score: score,
            time-spent-hours: time-spent-hours,
            completed-by: tx-sender
          }
        )
        (ok true)
      )
    )
  )
)

;; Read-only functions
(define-read-only (get-employee (employee-id uint))
  (map-get? employees { employee-id: employee-id })
)

(define-read-only (get-course (course-id uint))
  (map-get? courses { course-id: course-id })
)

(define-read-only (get-training-assignment (employee-id uint) (course-id uint))
  (map-get? training-assignments { employee-id: employee-id, course-id: course-id })
)

(define-read-only (get-training-completion (employee-id uint) (course-id uint))
  (map-get? training-completions { employee-id: employee-id, course-id: course-id })
)

(define-read-only (get-employee-count)
  (var-get employee-counter)
)

(define-read-only (get-course-count)
  (var-get course-counter)
)

(define-read-only (is-training-completed (employee-id uint) (course-id uint))
  (is-some (map-get? training-completions { employee-id: employee-id, course-id: course-id }))
)

(define-read-only (get-employee-training-status (employee-id uint) (course-id uint))
  (let ((assignment (map-get? training-assignments { employee-id: employee-id, course-id: course-id }))
        (completion (map-get? training-completions { employee-id: employee-id, course-id: course-id })))
    (if (is-some completion)
      (some "completed")
      (if (is-some assignment)
        (some (get status (unwrap-panic assignment)))
        none
      )
    )
  )
)

;; Utility functions
(define-public (deactivate-employee (employee-id uint))
  (let ((employee-data (map-get? employees { employee-id: employee-id })))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-some employee-data) ERR-EMPLOYEE-NOT-FOUND)

    (map-set employees
      { employee-id: employee-id }
      (merge (unwrap-panic employee-data) { is-active: false })
    )
    (ok true)
  )
)

(define-public (deactivate-course (course-id uint))
  (let ((course-data (map-get? courses { course-id: course-id })))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-some course-data) ERR-COURSE-NOT-FOUND)

    (map-set courses
      { course-id: course-id }
      (merge (unwrap-panic course-data) { is-active: false })
    )
    (ok true)
  )
)

(define-read-only (get-overdue-assignments (current-block uint))
  ;; This would need to be implemented with a more complex query system
  ;; For now, returning a placeholder response
  (ok "overdue-assignments-query-not-implemented")
)
