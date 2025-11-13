;; Infection Control Coordinator Smart Contract
;; Manages dental practice sterilization protocols, staff training, compliance audits, and patient safety

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-data (err u104))

;; Data Variables
(define-data-var sterilization-counter uint u0)
(define-data-var training-counter uint u0)
(define-data-var audit-counter uint u0)
(define-data-var equipment-counter uint u0)

;; Data Maps
(define-map sterilization-records
    { record-id: uint }
    {
        equipment-id: (string-ascii 50),
        load-description: (string-ascii 200),
        cycle-start: uint,
        cycle-end: uint,
        temperature: uint,
        pressure: uint,
        result: (string-ascii 20),
        operator: principal,
        biological-indicator: (optional (string-ascii 50)),
        chemical-indicator: (optional (string-ascii 50)),
        is-validated: bool
    }
)

(define-map staff-training
    { staff-id: principal, training-id: uint }
    {
        training-type: (string-ascii 100),
        completion-date: uint,
        expiration-date: uint,
        instructor: (string-ascii 100),
        certification-number: (optional (string-ascii 50)),
        hours-completed: uint,
        competency-verified: bool,
        verifier: principal
    }
)

(define-map training-sequences
    { staff-id: principal }
    { count: uint }
)

(define-map compliance-audits
    { audit-id: uint }
    {
        audit-type: (string-ascii 100),
        audit-date: uint,
        auditor: principal,
        status: (string-ascii 30),
        findings: (string-ascii 500),
        corrective-actions: (string-ascii 500),
        follow-up-date: (optional uint),
        is-completed: bool
    }
)

(define-map sterilization-equipment
    { equipment-id: uint }
    {
        equipment-name: (string-ascii 100),
        equipment-type: (string-ascii 50),
        manufacturer: (string-ascii 100),
        serial-number: (string-ascii 100),
        installation-date: uint,
        last-maintenance: uint,
        next-maintenance: uint,
        is-operational: bool,
        location: (string-ascii 100)
    }
)

(define-map biological-monitoring
    { test-id: uint, equipment-id: (string-ascii 50) }
    {
        test-date: uint,
        test-type: (string-ascii 50),
        incubation-start: uint,
        incubation-end: uint,
        result: (string-ascii 20),
        lot-number: (string-ascii 50),
        tested-by: principal,
        reviewed-by: (optional principal)
    }
)

(define-map test-sequences
    { equipment-id: (string-ascii 50) }
    { count: uint }
)

(define-map corrective-action-records
    { action-id: uint }
    {
        related-audit: uint,
        issue-description: (string-ascii 500),
        action-taken: (string-ascii 500),
        responsible-party: principal,
        due-date: uint,
        completion-date: (optional uint),
        is-completed: bool,
        verification: (optional (string-ascii 200))
    }
)

(define-map action-counter-map
    { key: (string-ascii 10) }
    { value: uint }
)

(define-map authorized-personnel
    { staff-address: principal }
    {
        role: (string-ascii 50),
        authorization-date: uint,
        is-active: bool,
        supervisor: (optional principal)
    }
)

(define-map osha-compliance-records
    { record-id: uint }
    {
        compliance-area: (string-ascii 100),
        last-review: uint,
        next-review: uint,
        status: (string-ascii 30),
        documentation: (string-ascii 500),
        responsible-party: principal
    }
)

(define-map patient-safety-incidents
    { incident-id: uint }
    {
        incident-date: uint,
        incident-type: (string-ascii 100),
        description: (string-ascii 500),
        affected-equipment: (optional (string-ascii 50)),
        reported-by: principal,
        investigation-status: (string-ascii 30),
        resolution: (optional (string-ascii 500))
    }
)

;; Authorization Functions
(define-public (authorize-personnel (staff principal) (role (string-ascii 50)) (supervisor (optional principal)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-personnel
            { staff-address: staff }
            {
                role: role,
                authorization-date: block-height,
                is-active: true,
                supervisor: supervisor
            }
        ))
    )
)

(define-public (revoke-authorization (staff principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-personnel
            { staff-address: staff }
            {
                role: "none",
                authorization-date: block-height,
                is-active: false,
                supervisor: none
            }
        ))
    )
)

(define-read-only (is-authorized (staff principal))
    (match (map-get? authorized-personnel { staff-address: staff })
        staff-info (get is-active staff-info)
        false
    )
)

;; Sterilization Management
(define-public (record-sterilization
    (equipment-id (string-ascii 50))
    (load-description (string-ascii 200))
    (temperature uint)
    (pressure uint)
    (result (string-ascii 20))
    (biological-indicator (optional (string-ascii 50)))
    (chemical-indicator (optional (string-ascii 50)))
)
    (let
        (
            (new-record-id (+ (var-get sterilization-counter) u1))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set sterilization-records
            { record-id: new-record-id }
            {
                equipment-id: equipment-id,
                load-description: load-description,
                cycle-start: block-height,
                cycle-end: (+ block-height u10),
                temperature: temperature,
                pressure: pressure,
                result: result,
                operator: tx-sender,
                biological-indicator: biological-indicator,
                chemical-indicator: chemical-indicator,
                is-validated: false
            }
        )
        
        (var-set sterilization-counter new-record-id)
        (ok new-record-id)
    )
)

(define-public (validate-sterilization (record-id uint) (validator principal))
    (let
        (
            (record (unwrap! (map-get? sterilization-records { record-id: record-id }) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set sterilization-records
            { record-id: record-id }
            (merge record { is-validated: true })
        )
        
        (ok true)
    )
)

;; Equipment Management
(define-public (register-equipment
    (equipment-name (string-ascii 100))
    (equipment-type (string-ascii 50))
    (manufacturer (string-ascii 100))
    (serial-number (string-ascii 100))
    (location (string-ascii 100))
)
    (let
        (
            (new-equipment-id (+ (var-get equipment-counter) u1))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set sterilization-equipment
            { equipment-id: new-equipment-id }
            {
                equipment-name: equipment-name,
                equipment-type: equipment-type,
                manufacturer: manufacturer,
                serial-number: serial-number,
                installation-date: block-height,
                last-maintenance: block-height,
                next-maintenance: (+ block-height u1000),
                is-operational: true,
                location: location
            }
        )
        
        (var-set equipment-counter new-equipment-id)
        (ok new-equipment-id)
    )
)

(define-public (update-equipment-maintenance (equipment-id uint) (next-maintenance uint))
    (let
        (
            (equipment (unwrap! (map-get? sterilization-equipment { equipment-id: equipment-id }) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set sterilization-equipment
            { equipment-id: equipment-id }
            (merge equipment {
                last-maintenance: block-height,
                next-maintenance: next-maintenance
            })
        )
        
        (ok true)
    )
)

;; Biological Monitoring
(define-public (record-spore-test
    (equipment-id (string-ascii 50))
    (test-type (string-ascii 50))
    (result (string-ascii 20))
    (lot-number (string-ascii 50))
)
    (let
        (
            (current-seq (default-to { count: u0 } (map-get? test-sequences { equipment-id: equipment-id })))
            (new-test-id (+ (get count current-seq) u1))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set biological-monitoring
            { test-id: new-test-id, equipment-id: equipment-id }
            {
                test-date: block-height,
                test-type: test-type,
                incubation-start: block-height,
                incubation-end: (+ block-height u168),
                result: result,
                lot-number: lot-number,
                tested-by: tx-sender,
                reviewed-by: none
            }
        )
        
        (map-set test-sequences { equipment-id: equipment-id } { count: new-test-id })
        (ok new-test-id)
    )
)

;; Staff Training
(define-public (record-training
    (staff-id principal)
    (training-type (string-ascii 100))
    (expiration-date uint)
    (instructor (string-ascii 100))
    (hours-completed uint)
    (certification-number (optional (string-ascii 50)))
)
    (let
        (
            (current-seq (default-to { count: u0 } (map-get? training-sequences { staff-id: staff-id })))
            (new-training-id (+ (get count current-seq) u1))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set staff-training
            { staff-id: staff-id, training-id: new-training-id }
            {
                training-type: training-type,
                completion-date: block-height,
                expiration-date: expiration-date,
                instructor: instructor,
                certification-number: certification-number,
                hours-completed: hours-completed,
                competency-verified: false,
                verifier: tx-sender
            }
        )
        
        (map-set training-sequences { staff-id: staff-id } { count: new-training-id })
        (var-set training-counter (+ (var-get training-counter) u1))
        (ok new-training-id)
    )
)

(define-public (verify-competency (staff-id principal) (training-id uint))
    (let
        (
            (training (unwrap! (map-get? staff-training { staff-id: staff-id, training-id: training-id }) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set staff-training
            { staff-id: staff-id, training-id: training-id }
            (merge training { competency-verified: true })
        )
        
        (ok true)
    )
)

;; Compliance Audits
(define-public (conduct-audit
    (audit-type (string-ascii 100))
    (status (string-ascii 30))
    (findings (string-ascii 500))
    (corrective-actions (string-ascii 500))
)
    (let
        (
            (new-audit-id (+ (var-get audit-counter) u1))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set compliance-audits
            { audit-id: new-audit-id }
            {
                audit-type: audit-type,
                audit-date: block-height,
                auditor: tx-sender,
                status: status,
                findings: findings,
                corrective-actions: corrective-actions,
                follow-up-date: none,
                is-completed: false
            }
        )
        
        (var-set audit-counter new-audit-id)
        (ok new-audit-id)
    )
)

(define-public (complete-audit (audit-id uint) (follow-up-date uint))
    (let
        (
            (audit (unwrap! (map-get? compliance-audits { audit-id: audit-id }) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
        
        (map-set compliance-audits
            { audit-id: audit-id }
            (merge audit {
                follow-up-date: (some follow-up-date),
                is-completed: true
            })
        )
        
        (ok true)
    )
)

;; Read-only Functions
(define-read-only (get-sterilization-record (record-id uint))
    (map-get? sterilization-records { record-id: record-id })
)

(define-read-only (get-equipment (equipment-id uint))
    (map-get? sterilization-equipment { equipment-id: equipment-id })
)

(define-read-only (get-spore-test (test-id uint) (equipment-id (string-ascii 50)))
    (map-get? biological-monitoring { test-id: test-id, equipment-id: equipment-id })
)

(define-read-only (get-training-record (staff-id principal) (training-id uint))
    (map-get? staff-training { staff-id: staff-id, training-id: training-id })
)

(define-read-only (get-audit (audit-id uint))
    (map-get? compliance-audits { audit-id: audit-id })
)

(define-read-only (get-personnel-authorization (staff principal))
    (map-get? authorized-personnel { staff-address: staff })
)

(define-read-only (get-sterilization-count)
    (var-get sterilization-counter)
)

(define-read-only (get-training-count)
    (var-get training-counter)
)

(define-read-only (get-audit-count)
    (var-get audit-counter)
)

(define-read-only (get-equipment-count)
    (var-get equipment-counter)
)

(define-read-only (get-training-sequence (staff-id principal))
    (default-to { count: u0 } (map-get? training-sequences { staff-id: staff-id }))
)

(define-read-only (get-test-sequence (equipment-id (string-ascii 50)))
    (default-to { count: u0 } (map-get? test-sequences { equipment-id: equipment-id }))
)

