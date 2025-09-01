;; Banking Customer Complaint Resolution Smart Contract
;; A comprehensive system for managing banking customer complaints with transparency and compliance

;; Constants for error handling
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-COMPLAINT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-STATUS (err u102))
(define-constant ERR-ALREADY-RESOLVED (err u103))
(define-constant ERR-INVALID-CATEGORY (err u104))
(define-constant ERR-INVALID-SEVERITY (err u105))
(define-constant ERR-INVESTIGATION-NOT-FOUND (err u106))
(define-constant ERR-INVALID-RATING (err u107))
(define-constant ERR-ESCALATION-NOT-ALLOWED (err u108))

;; Contract owner and authorized personnel
(define-data-var contract-owner principal tx-sender)
(define-map authorized-staff principal bool)
(define-map investigators principal bool)
(define-map ombudsman-staff principal bool)

;; Complaint categories
(define-constant CATEGORY-ACCOUNT u1)
(define-constant CATEGORY-TRANSACTION u2)
(define-constant CATEGORY-FEES u3)
(define-constant CATEGORY-CUSTOMER-SERVICE u4)
(define-constant CATEGORY-LOAN u5)
(define-constant CATEGORY-CARD u6)
(define-constant CATEGORY-OTHER u7)

;; Severity levels
(define-constant SEVERITY-LOW u1)
(define-constant SEVERITY-MEDIUM u2)
(define-constant SEVERITY-HIGH u3)
(define-constant SEVERITY-CRITICAL u4)

;; Status constants
(define-constant STATUS-SUBMITTED u1)
(define-constant STATUS-ASSIGNED u2)
(define-constant STATUS-INVESTIGATING u3)
(define-constant STATUS-PENDING-RESPONSE u4)
(define-constant STATUS-ESCALATED u5)
(define-constant STATUS-RESOLVED u6)
(define-constant STATUS-CLOSED u7)

;; Investigation stages
(define-constant STAGE-INITIAL-REVIEW u1)
(define-constant STAGE-EVIDENCE-COLLECTION u2)
(define-constant STAGE-ANALYSIS u3)
(define-constant STAGE-RESOLUTION-PROPOSAL u4)
(define-constant STAGE-FINAL-REVIEW u5)

;; Data variables for system metrics
(define-data-var total-complaints uint u0)
(define-data-var resolved-complaints uint u0)
(define-data-var escalated-complaints uint u0)
(define-data-var average-resolution-time uint u0)

;; Main complaint data structure
(define-map complaints uint {
    customer: principal,
    category: uint,
    severity: uint,
    title: (string-ascii 200),
    description: (string-utf8 1000),
    submitted-at: uint,
    status: uint,
    assigned-investigator: (optional principal),
    target-resolution-date: uint,
    actual-resolution-date: (optional uint),
    customer-satisfaction: (optional uint),
    resolution-summary: (optional (string-utf8 500))
})

;; Investigation tracking
(define-map investigations uint {
    complaint-id: uint,
    investigator: principal,
    current-stage: uint,
    started-at: uint,
    evidence-collected: (list 10 (string-utf8 200)),
    findings: (optional (string-utf8 800)),
    recommendations: (optional (string-utf8 500)),
    completed-at: (optional uint)
})

;; Escalation records
(define-map escalations uint {
    complaint-id: uint,
    escalated-by: principal,
    escalated-to: principal,
    escalation-reason: (string-utf8 300),
    escalated-at: uint,
    resolved-at: (optional uint)
})

;; Performance metrics by investigator
(define-map investigator-metrics principal {
    total-assigned: uint,
    total-resolved: uint,
    average-resolution-days: uint,
    satisfaction-rating: uint
})

;; System configuration
(define-map system-config (string-ascii 50) uint)

;; Initialize system configuration
(map-set system-config "max-resolution-days" u30)
(map-set system-config "escalation-threshold-days" u15)
(map-set system-config "auto-close-days" u90)

;; Helper functions
(define-private (is-authorized-staff (user principal))
    (default-to false (map-get? authorized-staff user))
)

(define-private (is-investigator (user principal))
    (default-to false (map-get? investigators user))
)

(define-private (is-ombudsman (user principal))
    (default-to false (map-get? ombudsman-staff user))
)

(define-private (is-valid-category (category uint))
    (and (>= category CATEGORY-ACCOUNT) (<= category CATEGORY-OTHER))
)

(define-private (is-valid-severity (severity uint))
    (and (>= severity SEVERITY-LOW) (<= severity SEVERITY-CRITICAL))
)

(define-private (is-valid-status (status uint))
    (and (>= status STATUS-SUBMITTED) (<= status STATUS-CLOSED))
)

(define-private (calculate-resolution-days (start-time uint) (end-time uint))
    (/ (- end-time start-time) u144) ;; Approximate days (assuming 144 blocks per day)
)

;; Administrative functions
(define-public (add-authorized-staff (staff principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (map-set authorized-staff staff true)
        (ok true)
    )
)

(define-public (add-investigator (investigator principal))
    (begin
        (asserts! (is-authorized-staff tx-sender) ERR-NOT-AUTHORIZED)
        (map-set investigators investigator true)
        (map-set investigator-metrics investigator {
            total-assigned: u0,
            total-resolved: u0,
            average-resolution-days: u0,
            satisfaction-rating: u0
        })
        (ok true)
    )
)

(define-public (add-ombudsman-staff (staff principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (map-set ombudsman-staff staff true)
        (ok true)
    )
)

;; Core complaint management functions
(define-public (submit-complaint 
    (category uint) 
    (severity uint) 
    (title (string-ascii 200)) 
    (description (string-utf8 1000)))
    (let ((complaint-id (+ (var-get total-complaints) u1))
          (target-days (default-to u30 (map-get? system-config "max-resolution-days"))))
        (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
        (asserts! (is-valid-severity severity) ERR-INVALID-SEVERITY)
        
        (map-set complaints complaint-id {
            customer: tx-sender,
            category: category,
            severity: severity,
            title: title,
            description: description,
            submitted-at: block-height,
            status: STATUS-SUBMITTED,
            assigned-investigator: none,
            target-resolution-date: (+ block-height (* target-days u144)),
            actual-resolution-date: none,
            customer-satisfaction: none,
            resolution-summary: none
        })
        
        (var-set total-complaints complaint-id)
        (ok complaint-id)
    )
)

(define-public (assign-investigator (complaint-id uint) (investigator principal))
    (let ((complaint (unwrap! (map-get? complaints complaint-id) ERR-COMPLAINT-NOT-FOUND)))
        (asserts! (is-authorized-staff tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-investigator investigator) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status complaint) STATUS-SUBMITTED) ERR-INVALID-STATUS)
        
        ;; Update complaint with investigator assignment
        (map-set complaints complaint-id (merge complaint {
            assigned-investigator: (some investigator),
            status: STATUS-ASSIGNED
        }))
        
        ;; Create investigation record
        (map-set investigations complaint-id {
            complaint-id: complaint-id,
            investigator: investigator,
            current-stage: STAGE-INITIAL-REVIEW,
            started-at: block-height,
            evidence-collected: (list),
            findings: none,
            recommendations: none,
            completed-at: none
        })
        
        ;; Update investigator metrics
        (match (map-get? investigator-metrics investigator)
            metrics (map-set investigator-metrics investigator 
                        (merge metrics {total-assigned: (+ (get total-assigned metrics) u1)}))
            (map-set investigator-metrics investigator {
                total-assigned: u1,
                total-resolved: u0,
                average-resolution-days: u0,
                satisfaction-rating: u0
            })
        )
        
        (ok true)
    )
)

(define-public (update-investigation-stage (complaint-id uint) (new-stage uint))
    (let ((investigation (unwrap! (map-get? investigations complaint-id) ERR-INVESTIGATION-NOT-FOUND))
          (complaint (unwrap! (map-get? complaints complaint-id) ERR-COMPLAINT-NOT-FOUND)))
        (asserts! (is-eq tx-sender (get investigator investigation)) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= new-stage STAGE-INITIAL-REVIEW) (<= new-stage STAGE-FINAL-REVIEW)) ERR-INVALID-STATUS)
        
        (map-set investigations complaint-id (merge investigation {
            current-stage: new-stage
        }))
        
        ;; Update complaint status based on stage
        (let ((new-status (if (is-eq new-stage STAGE-FINAL-REVIEW) 
                             STATUS-PENDING-RESPONSE 
                             STATUS-INVESTIGATING)))
            (map-set complaints complaint-id (merge complaint {status: new-status}))
        )
        
        (ok true)
    )
)

(define-public (add-evidence (complaint-id uint) (evidence (string-utf8 200)))
    (let ((investigation (unwrap! (map-get? investigations complaint-id) ERR-INVESTIGATION-NOT-FOUND)))
        (asserts! (is-eq tx-sender (get investigator investigation)) ERR-NOT-AUTHORIZED)
        
        (let ((current-evidence (get evidence-collected investigation)))
            (map-set investigations complaint-id (merge investigation {
                evidence-collected: (unwrap! (as-max-len? (append current-evidence evidence) u10) ERR-INVALID-STATUS)
            }))
        )
        (ok true)
    )
)

(define-public (record-findings (complaint-id uint) (findings (string-utf8 800)) (recommendations (string-utf8 500)))
    (let ((investigation (unwrap! (map-get? investigations complaint-id) ERR-INVESTIGATION-NOT-FOUND)))
        (asserts! (is-eq tx-sender (get investigator investigation)) ERR-NOT-AUTHORIZED)
        
        (map-set investigations complaint-id (merge investigation {
            findings: (some findings),
            recommendations: (some recommendations)
        }))
        (ok true)
    )
)

(define-public (resolve-complaint (complaint-id uint) (resolution-summary (string-utf8 500)))
    (let ((complaint (unwrap! (map-get? complaints complaint-id) ERR-COMPLAINT-NOT-FOUND))
          (investigation (unwrap! (map-get? investigations complaint-id) ERR-INVESTIGATION-NOT-FOUND)))
        (asserts! (is-eq tx-sender (get investigator investigation)) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq (get status complaint) STATUS-RESOLVED)) ERR-ALREADY-RESOLVED)
        
        ;; Update complaint as resolved
        (map-set complaints complaint-id (merge complaint {
            status: STATUS-RESOLVED,
            actual-resolution-date: (some block-height),
            resolution-summary: (some resolution-summary)
        }))
        
        ;; Complete investigation
        (map-set investigations complaint-id (merge investigation {
            completed-at: (some block-height)
        }))
        
        ;; Update system metrics
        (var-set resolved-complaints (+ (var-get resolved-complaints) u1))
        
        ;; Update investigator metrics
        (let ((investigator (get investigator investigation))
              (resolution-days (calculate-resolution-days (get started-at investigation) block-height)))
            (match (map-get? investigator-metrics investigator)
                metrics (map-set investigator-metrics investigator 
                           (merge metrics {
                               total-resolved: (+ (get total-resolved metrics) u1),
                               average-resolution-days: (/ (+ (* (get average-resolution-days metrics) 
                                                                 (get total-resolved metrics)) 
                                                              resolution-days) 
                                                           (+ (get total-resolved metrics) u1))
                           }))
                false
            )
        )
        
        (ok true)
    )
)

(define-public (escalate-complaint (complaint-id uint) (escalation-reason (string-utf8 300)) (ombudsman principal))
    (let ((complaint (unwrap! (map-get? complaints complaint-id) ERR-COMPLAINT-NOT-FOUND)))
        (asserts! (or (is-authorized-staff tx-sender) (is-eq tx-sender (get customer complaint))) ERR-NOT-AUTHORIZED)
        (asserts! (is-ombudsman ombudsman) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq (get status complaint) STATUS-RESOLVED)) ERR-ESCALATION-NOT-ALLOWED)
        
        ;; Update complaint status
        (map-set complaints complaint-id (merge complaint {
            status: STATUS-ESCALATED
        }))
        
        ;; Create escalation record
        (map-set escalations complaint-id {
            complaint-id: complaint-id,
            escalated-by: tx-sender,
            escalated-to: ombudsman,
            escalation-reason: escalation-reason,
            escalated-at: block-height,
            resolved-at: none
        })
        
        ;; Update system metrics
        (var-set escalated-complaints (+ (var-get escalated-complaints) u1))
        
        (ok true)
    )
)

(define-public (rate-resolution (complaint-id uint) (satisfaction-rating uint))
    (let ((complaint (unwrap! (map-get? complaints complaint-id) ERR-COMPLAINT-NOT-FOUND)))
        (asserts! (is-eq tx-sender (get customer complaint)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status complaint) STATUS-RESOLVED) ERR-INVALID-STATUS)
        (asserts! (and (>= satisfaction-rating u1) (<= satisfaction-rating u5)) ERR-INVALID-RATING)
        
        (map-set complaints complaint-id (merge complaint {
            customer-satisfaction: (some satisfaction-rating),
            status: STATUS-CLOSED
        }))
        
        ;; Update investigator satisfaction metrics
        (match (get assigned-investigator complaint)
            investigator (match (map-get? investigator-metrics investigator)
                           metrics (let ((total-resolved (get total-resolved metrics))
                                        (current-rating (get satisfaction-rating metrics))
                                        (new-rating (if (is-eq total-resolved u0) 
                                                       satisfaction-rating 
                                                       (/ (+ (* current-rating total-resolved) satisfaction-rating) 
                                                          (+ total-resolved u1)))))
                                       (map-set investigator-metrics investigator 
                                                 (merge metrics {satisfaction-rating: new-rating})))
                           false)
            false
        )
        
        (ok true)
    )
)

;; Read-only functions for data retrieval
(define-read-only (get-complaint (complaint-id uint))
    (map-get? complaints complaint-id)
)

(define-read-only (get-investigation (complaint-id uint))
    (map-get? investigations complaint-id)
)

(define-read-only (get-escalation (complaint-id uint))
    (map-get? escalations complaint-id)
)

(define-read-only (get-investigator-metrics (investigator principal))
    (map-get? investigator-metrics investigator)
)

(define-read-only (get-system-metrics)
    {
        total-complaints: (var-get total-complaints),
        resolved-complaints: (var-get resolved-complaints),
        escalated-complaints: (var-get escalated-complaints),
        resolution-rate: (if (> (var-get total-complaints) u0) 
                           (/ (* (var-get resolved-complaints) u100) (var-get total-complaints)) 
                           u0),
        escalation-rate: (if (> (var-get total-complaints) u0) 
                          (/ (* (var-get escalated-complaints) u100) (var-get total-complaints)) 
                          u0)
    }
)

(define-read-only (get-complaints-by-status (status uint))
    (ok status) ;; Placeholder - in practice would filter complaints by status
)

(define-read-only (get-overdue-complaints)
    (ok (var-get total-complaints)) ;; Placeholder - would return complaints past target date
)

;; Regulatory reporting functions
(define-read-only (generate-compliance-report (start-block uint) (end-block uint))
    {
        period-start: start-block,
        period-end: end-block,
        total-complaints-period: (var-get total-complaints), ;; Would filter by period in practice
        resolved-period: (var-get resolved-complaints),
        escalated-period: (var-get escalated-complaints),
        average-resolution-time: (var-get average-resolution-time)
    }
)

(define-read-only (get-customer-complaints (customer principal))
    (ok customer) ;; Placeholder - would return all complaints for customer
)
