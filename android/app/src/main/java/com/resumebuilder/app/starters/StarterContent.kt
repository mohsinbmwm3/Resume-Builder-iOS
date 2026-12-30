package com.resumebuilder.app.starters

import com.resumebuilder.app.data.SectionKind
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.ResumeTemplate


/// The written content for each starter. All people, employers, schools and contact details are
/// invented. Emails use example.com and phone numbers use the reserved 555-01xx range.
object StarterContent {

    // MARK: Technology

    fun dataAnalyst(): Resume {
        return StarterBuilder.make(
            title = "Data analyst sample", name = "Samuel Price", headline = "Data Analyst",
            email = "samuel.price@example.com", phone = "+1 (919) 555-0116", location = "Raleigh, NC",
            links = listOf(Pair("Portfolio", "https://portfolio.example.com")),
            summary = "Data analyst with 5 years of experience turning messy data into clear decisions for retail and logistics teams. Builds dashboards people actually open, explains findings in plain language, and keeps data quality high.",
            skills = listOf(
                Pair("Analysis", listOf("SQL, Python (pandas), Excel, statistics, A/B testing, forecasting")),
                Pair("Tools", listOf("Tableau, Power BI, dbt, Git, Jupyter")),
                Pair("Working style", listOf("Stakeholder interviews, clear written summaries, documentation"))
            ),
            jobs = listOf(
                StarterJob(org = "Brightway Retail Group", role = "Senior data analyst", place = "Raleigh, NC",
                           from = YearMonth(2022, 2), to = null, bullets = listOf(
                    "Built a weekly sales dashboard used by 40 store managers, cutting manual reporting time by 12 hours a week.",
                    "Ran pricing tests across 60 stores and recommended a change that raised margin by 2.3%.",
                    "Cleaned and modeled 8 million monthly transactions in SQL and dbt, reducing report errors by 35%.")),
                StarterJob(org = "Cedar Point Logistics", role = "Data analyst", place = "Durham, NC",
                           from = YearMonth(2019, 7), to = YearMonth(2022, 1), bullets = listOf(
                    "Forecasted delivery volume by region, improving driver scheduling accuracy by 18%.",
                    "Automated monthly carrier cost reports in Python, saving two days of work each month."))
            ),
            schools = listOf(StarterSchool(name = "Piedmont State University", degree = "B.S., Statistics", place = "Raleigh, NC", from = 2015, to = 2019)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Certifications", items = listOf(
                Pair("Tableau Desktop Specialist", null),
                Pair("Google Data Analytics Certificate", null)))),
            template = ResumeTemplate.Modern, accentHex = "#0E7490")
    }

    // MARK: Healthcare

    fun nurse(): Resume {
        return StarterBuilder.make(
            title = "Registered nurse sample", name = "Emily Carter", headline = "Registered Nurse, Medical-Surgical",
            email = "emily.carter@example.com", phone = "+1 (312) 555-0124", location = "Chicago, IL",
            summary = "Compassionate registered nurse with 7 years of medical-surgical experience. Calm in busy units, careful with medication safety, and skilled at teaching patients and families what to expect.",
            skills = listOf(
                Pair("Clinical", listOf("Medication administration, IV therapy, wound care, telemetry, post-operative care, patient assessment")),
                Pair("Systems and safety", listOf("Electronic health records, infection control, fall prevention, HIPAA")),
                Pair("People", listOf("Patient and family education, team handoffs, mentoring new nurses"))
            ),
            jobs = listOf(
                StarterJob(org = "Maple Grove Hospital", role = "Registered nurse, Medical-Surgical Unit", place = "Chicago, IL",
                           from = YearMonth(2020, 3), to = null, bullets = listOf(
                    "Care for 5 to 6 patients per shift on a 32-bed unit, keeping medication errors at zero over 3 years.",
                    "Precept 8 new graduate nurses and lead a monthly skills refresher for the unit.",
                    "Helped cut average fall rates by 20% by introducing hourly rounding and bed-alarm checks.")),
                StarterJob(org = "Lakeside Community Clinic", role = "Staff nurse", place = "Evanston, IL",
                           from = YearMonth(2017, 9), to = YearMonth(2020, 2), bullets = listOf(
                    "Triaged up to 40 patients a day and coordinated follow-up care with physicians.",
                    "Gave vaccinations and chronic disease teaching to adults and children."))
            ),
            schools = listOf(StarterSchool(name = "Great Lakes University", degree = "B.S., Nursing", place = "Chicago, IL", from = 2013, to = 2017)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Licenses and certifications", items = listOf(
                Pair("Registered Nurse (RN), Illinois", null),
                Pair("Basic Life Support (BLS)", null),
                Pair("Advanced Cardiac Life Support (ACLS)", null)))),
            template = ResumeTemplate.Modern, accentHex = "#0F766E")
    }

    fun medicalOffice(): Resume {
        return StarterBuilder.make(
            title = "Medical office administrator sample", name = "Daniel Hughes", headline = "Medical Office Administrator",
            email = "daniel.hughes@example.com", phone = "+1 (602) 555-0131", location = "Phoenix, AZ",
            summary = "Organized medical office administrator with 6 years in busy clinics. Keeps schedules full, claims clean and patients at ease, and is comfortable with insurance verification and billing questions.",
            skills = listOf(
                Pair("Front office", listOf("Scheduling, check-in and check-out, phone triage, insurance verification, referrals")),
                Pair("Billing and records", listOf("Medical coding basics, claims follow-up, EHR data entry, HIPAA compliance")),
                Pair("Software", listOf("Electronic health records, Microsoft Office, appointment reminder systems"))
            ),
            jobs = listOf(
                StarterJob(org = "Desert Springs Family Practice", role = "Office administrator", place = "Phoenix, AZ",
                           from = YearMonth(2021, 4), to = null, bullets = listOf(
                    "Manage the schedule for 4 providers and reduced no-shows by 25% with text reminders.",
                    "Verify insurance for 60+ patients a week, cutting claim denials by 15%.",
                    "Train and supervise 2 front-desk staff.")),
                StarterJob(org = "Northside Urgent Care", role = "Patient service representative", place = "Mesa, AZ",
                           from = YearMonth(2018, 6), to = YearMonth(2021, 3), bullets = listOf(
                    "Registered 80 patients a day and kept average wait-to-check-in under 5 minutes.",
                    "Collected copays and reconciled the daily cash drawer with no variance."))
            ),
            schools = listOf(StarterSchool(name = "Valley Community College", degree = "Certificate, Medical Office Administration", place = "Phoenix, AZ", from = 2017, to = 2018)),
            template = ResumeTemplate.Timeline, accentHex = "#0369A1")
    }

    // MARK: Education

    fun teacher(): Resume {
        return StarterBuilder.make(
            title = "Elementary teacher sample", name = "Sarah Mitchell", headline = "Elementary School Teacher, Grades 3 to 5",
            email = "sarah.mitchell@example.com", phone = "+1 (614) 555-0139", location = "Columbus, OH",
            summary = "Licensed elementary teacher with 8 years of experience building warm, structured classrooms where every child can grow. Strong in literacy, differentiated instruction and working closely with families.",
            skills = listOf(
                Pair("Teaching", listOf("Lesson planning, differentiated instruction, guided reading, classroom management, assessment")),
                Pair("Technology", listOf("Google Classroom, interactive whiteboards, learning apps, gradebook software")),
                Pair("Community", listOf("Parent communication, team planning, student support meetings"))
            ),
            jobs = listOf(
                StarterJob(org = "Northfield Elementary School", role = "Fourth grade teacher", place = "Columbus, OH",
                           from = YearMonth(2018, 8), to = null, bullets = listOf(
                    "Teach 26 students across all subjects, with 85% reaching grade-level reading by spring.",
                    "Lead the grade-level team, planning shared units and weekly data meetings.",
                    "Started a family reading night that grew from 12 to 70 attendees in two years.")),
                StarterJob(org = "Riverbend Elementary School", role = "Third grade teacher", place = "Dublin, OH",
                           from = YearMonth(2016, 8), to = YearMonth(2018, 6), bullets = listOf(
                    "Raised math benchmark scores by 14% using small-group instruction and weekly checks.",
                    "Created a classroom library of 400 books through grants and donations."))
            ),
            schools = listOf(
                StarterSchool(name = "Heartland University", degree = "M.Ed., Curriculum and Instruction", place = "Columbus, OH", from = 2019, to = 2021),
                StarterSchool(name = "Heartland University", degree = "B.A., Elementary Education", place = "Columbus, OH", from = 2012, to = 2016)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Licenses and certifications", items = listOf(
                Pair("State Teaching License, Grades K to 5", null),
                Pair("Reading Endorsement", null)))),
            template = ResumeTemplate.Banner, accentHex = "#B45309")
    }

    // MARK: Sales and marketing

    fun sales(): Resume {
        return StarterBuilder.make(
            title = "Sales representative sample", name = "Michael Turner", headline = "Sales Representative, B2B",
            email = "michael.turner@example.com", phone = "+1 (214) 555-0142", location = "Dallas, TX",
            summary = "Results-driven sales representative who has beaten quota for 4 straight years. Builds trust fast, listens before pitching, and keeps customers long after the first sale.",
            skills = listOf(
                Pair("Selling", listOf("Prospecting, discovery calls, demos, negotiation, closing, account management")),
                Pair("Tools", listOf("CRM software, LinkedIn Sales Navigator, spreadsheets, proposal software")),
                Pair("Strengths", listOf("Active listening, follow-through, resilience, clear presentations"))
            ),
            jobs = listOf(
                StarterJob(org = "Summit Office Supply", role = "Account executive", place = "Dallas, TX",
                           from = YearMonth(2021, 1), to = null, bullets = listOf(
                    "Closed 118% of annual quota in 2025 with 62 new accounts worth 1.4 million dollars.",
                    "Grew existing accounts by 22% through quarterly reviews and bundled offers.",
                    "Trained 5 new reps on discovery questions, helping them reach quota 2 months faster.")),
                StarterJob(org = "Pinnacle Print and Design", role = "Inside sales representative", place = "Fort Worth, TX",
                           from = YearMonth(2018, 6), to = YearMonth(2020, 12), bullets = listOf(
                    "Made 60 outbound calls a day and booked 15 qualified meetings a week.",
                    "Ranked first of 12 reps for new revenue in 2019."))
            ),
            schools = listOf(StarterSchool(name = "Lone Star University", degree = "B.B.A., Marketing", place = "Austin, TX", from = 2014, to = 2018)),
            template = ResumeTemplate.Accent, accentHex = "#B91C1C")
    }

    fun marketing(): Resume {
        return StarterBuilder.make(
            title = "Marketing manager sample", name = "Olivia Bennett", headline = "Marketing Manager",
            email = "olivia.bennett@example.com", phone = "+1 (206) 555-0153", location = "Seattle, WA",
            links = listOf(Pair("Portfolio", "https://portfolio.example.com")),
            summary = "Marketing manager with 8 years of experience growing consumer brands through content, email and paid campaigns. Combines creative instincts with careful measurement, and leads small teams that ship on time.",
            skills = listOf(
                Pair("Marketing", listOf("Campaign strategy, content marketing, email and lifecycle, paid social, SEO, brand voice")),
                Pair("Analytics and tools", listOf("Google Analytics, HubSpot, Mailchimp, Canva, spreadsheets, A/B testing")),
                Pair("Leadership", listOf("Team coaching, agency management, budgeting, cross-team planning"))
            ),
            jobs = listOf(
                StarterJob(org = "Evergreen Home Goods", role = "Marketing manager", place = "Seattle, WA",
                           from = YearMonth(2021, 5), to = null, bullets = listOf(
                    "Lead a team of 4 and a 600,000 dollar yearly budget across email, social and paid channels.",
                    "Redesigned the welcome email series, lifting first-order conversion by 31%.",
                    "Grew organic website traffic by 48% in 18 months with a new content and SEO plan.")),
                StarterJob(org = "Tidewater Outdoor Co.", role = "Digital marketing specialist", place = "Portland, OR",
                           from = YearMonth(2017, 3), to = YearMonth(2021, 4), bullets = listOf(
                    "Launched the brand's first paid social program, reaching a 3.8x return on ad spend.",
                    "Grew the email list from 20,000 to 95,000 subscribers."))
            ),
            schools = listOf(StarterSchool(name = "Cascade University", degree = "B.A., Communications", place = "Seattle, WA", from = 2012, to = 2016)),
            template = ResumeTemplate.Ribbon, accentHex = "#7C3AED")
    }

    // MARK: Service

    fun support(): Resume {
        return StarterBuilder.make(
            title = "Customer support specialist sample", name = "Ethan Parker", headline = "Customer Support Specialist",
            email = "ethan.parker@example.com", phone = "+1 (303) 555-0167", location = "Denver, CO",
            summary = "Customer support specialist with 5 years of phone, chat and email experience. Known for staying patient with frustrated customers, solving problems on the first contact, and writing help articles that reduce repeat tickets.",
            skills = listOf(
                Pair("Support", listOf("Phone, chat and email support, troubleshooting, de-escalation, refunds and returns, escalation handling")),
                Pair("Tools", listOf("Zendesk, Salesforce Service Cloud, Slack, knowledge base writing, remote screen sharing")),
                Pair("Strengths", listOf("Empathy, clear writing, working under pressure, quick learning of new products"))
            ),
            jobs = listOf(
                StarterJob(org = "Clearwater Software", role = "Customer support specialist", place = "Denver, CO",
                           from = YearMonth(2021, 8), to = null, bullets = listOf(
                    "Resolve about 45 tickets a day with a 96% satisfaction score, the top 10% of the team.",
                    "Wrote 40 help articles that reduced repeat tickets about billing by 22%.",
                    "Mentor new hires through their first 30 days.")),
                StarterJob(org = "Front Range Telecom", role = "Call center representative", place = "Aurora, CO",
                           from = YearMonth(2019, 2), to = YearMonth(2021, 7), bullets = listOf(
                    "Handled 70 calls a day and kept average handle time 15% under target.",
                    "Earned Employee of the Quarter twice for customer feedback."))
            ),
            schools = listOf(StarterSchool(name = "Mile High Community College", degree = "A.A., Business Administration", place = "Denver, CO", from = 2016, to = 2018)),
            template = ResumeTemplate.Spotlight, accentHex = "#0891B2")
    }

    fun retailManager(): Resume {
        return StarterBuilder.make(
            title = "Retail store manager sample", name = "Jessica Reynolds", headline = "Retail Store Manager",
            email = "jessica.reynolds@example.com", phone = "+1 (704) 555-0171", location = "Charlotte, NC",
            summary = "Retail manager with 10 years of experience running high-volume stores. Hires well, coaches teams to hit sales goals, and keeps inventory, scheduling and customer service running smoothly.",
            skills = listOf(
                Pair("Management", listOf("Hiring and training, scheduling, coaching, performance reviews, loss prevention")),
                Pair("Operations", listOf("Inventory control, visual merchandising, budgeting, vendor ordering, cash handling")),
                Pair("Customer", listOf("Service recovery, loyalty programs, local community events"))
            ),
            jobs = listOf(
                StarterJob(org = "Willow and Oak Home", role = "Store manager", place = "Charlotte, NC",
                           from = YearMonth(2019, 4), to = null, bullets = listOf(
                    "Run a store with 22 employees and 3.2 million dollars in yearly sales, up 11% in 2025.",
                    "Cut staff turnover from 48% to 29% with better onboarding and weekly check-ins.",
                    "Reduced inventory shrink by 30% through cycle counts and tighter receiving.")),
                StarterJob(org = "Maple Street Apparel", role = "Assistant store manager", place = "Raleigh, NC",
                           from = YearMonth(2015, 7), to = YearMonth(2019, 3), bullets = listOf(
                    "Opened a new location, hiring and training 14 team members in 6 weeks.",
                    "Ranked in the top 5 of 40 stores for customer satisfaction three years in a row."))
            ),
            schools = listOf(StarterSchool(name = "Carolina State University", degree = "B.S., Business Management", place = "Raleigh, NC", from = 2011, to = 2015)),
            template = ResumeTemplate.Sidebar, accentHex = "#C2410C")
    }

    // MARK: Finance and legal

    fun accountant(): Resume {
        return StarterBuilder.make(
            title = "Accountant sample", name = "Rachel Morgan", headline = "Staff Accountant, CPA",
            email = "rachel.morgan@example.com", phone = "+1 (617) 555-0185", location = "Boston, MA",
            summary = "Detail-oriented CPA with 6 years of experience in month-end close, reconciliations and audit support. Improves processes quietly, meets deadlines, and explains numbers clearly to non-finance colleagues.",
            skills = listOf(
                Pair("Accounting", listOf("General ledger, month-end close, account reconciliation, accounts payable and receivable, financial statements, GAAP")),
                Pair("Tax and audit", listOf("Sales tax, 1099 reporting, audit preparation, internal controls")),
                Pair("Systems", listOf("QuickBooks, NetSuite, Excel (pivot tables, lookups), Power BI"))
            ),
            jobs = listOf(
                StarterJob(org = "Harbor and Finch LLP", role = "Staff accountant", place = "Boston, MA",
                           from = YearMonth(2021, 6), to = null, bullets = listOf(
                    "Support the month-end close for 12 clients, shortening the close from 9 to 6 business days.",
                    "Reconcile 80+ accounts monthly and resolved a 40,000 dollar variance before audit.",
                    "Built an Excel checklist adopted by the whole accounting team.")),
                StarterJob(org = "Beacon Hill Manufacturing", role = "Accounting associate", place = "Quincy, MA",
                           from = YearMonth(2018, 8), to = YearMonth(2021, 5), bullets = listOf(
                    "Processed 400 vendor invoices a month with 99.8% accuracy.",
                    "Helped prepare audit schedules that led to a clean audit opinion."))
            ),
            schools = listOf(StarterSchool(name = "Commonwealth University", degree = "B.S., Accounting", place = "Boston, MA", from = 2014, to = 2018)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Licenses", items = listOf(
                Pair("Certified Public Accountant (CPA), Massachusetts", null)))),
            template = ResumeTemplate.Executive, accentHex = "#1E3A8A")
    }

    fun paralegal(): Resume {
        return StarterBuilder.make(
            title = "Paralegal sample", name = "Megan Walsh", headline = "Litigation Paralegal",
            email = "megan.walsh@example.com", phone = "+1 (619) 555-0192", location = "San Diego, CA",
            summary = "Litigation paralegal with 7 years of experience supporting attorneys from filing through trial. Careful with deadlines and details, skilled at managing large document sets and preparing trial binders.",
            skills = listOf(
                Pair("Legal support", listOf("Case management, document review, e-discovery, drafting pleadings and motions, trial preparation, cite checking")),
                Pair("Research", listOf("Legal research databases, deposition summaries, client interviews")),
                Pair("Software", listOf("Case management systems, e-filing portals, Microsoft Office, document review platforms"))
            ),
            jobs = listOf(
                StarterJob(org = "Baxter, Lowe and Hart LLP", role = "Litigation paralegal", place = "San Diego, CA",
                           from = YearMonth(2020, 1), to = null, bullets = listOf(
                    "Support 4 attorneys on 30+ active cases, tracking every court deadline with no missed filings.",
                    "Led document review of 120,000 pages for a commercial dispute, finishing 2 weeks early.",
                    "Prepared exhibit lists and trial binders for 9 trials.")),
                StarterJob(org = "Coastal Legal Services", role = "Legal assistant", place = "San Diego, CA",
                           from = YearMonth(2017, 9), to = YearMonth(2019, 12), bullets = listOf(
                    "Drafted routine motions and correspondence, saving attorneys about 6 hours a week.",
                    "Organized client files and moved the office to a paperless system."))
            ),
            schools = listOf(StarterSchool(name = "Pacific Coast College", degree = "Paralegal Certificate (ABA-approved)", place = "San Diego, CA", from = 2016, to = 2017)),
            template = ResumeTemplate.Executive, accentHex = "#334155")
    }

    // MARK: Office

    fun adminAssistant(): Resume {
        return StarterBuilder.make(
            title = "Administrative assistant sample", name = "Lauren Foster", headline = "Administrative Assistant",
            email = "lauren.foster@example.com", phone = "+1 (404) 555-0108", location = "Atlanta, GA",
            summary = "Dependable administrative assistant with 6 years of experience supporting executives and busy offices. Handles calendars, travel and communication with a calm, organized approach.",
            skills = listOf(
                Pair("Office", listOf("Calendar and email management, travel booking, expense reports, meeting minutes, filing")),
                Pair("Software", listOf("Microsoft 365, Google Workspace, Slack, Zoom, Concur")),
                Pair("Strengths", listOf("Discretion, prioritizing, clear writing, quick problem solving"))
            ),
            jobs = listOf(
                StarterJob(org = "Peachtree Financial Partners", role = "Executive assistant", place = "Atlanta, GA",
                           from = YearMonth(2021, 3), to = null, bullets = listOf(
                    "Manage the calendar and travel for 3 senior leaders across two time zones.",
                    "Plan quarterly offsites for up to 60 people, finishing 8% under budget.",
                    "Created shared templates that cut onboarding paperwork time in half.")),
                StarterJob(org = "Midtown Dental Group", role = "Office coordinator", place = "Atlanta, GA",
                           from = YearMonth(2018, 5), to = YearMonth(2021, 2), bullets = listOf(
                    "Coordinated supplies and vendors for 3 locations.",
                    "Handled front desk, payroll data entry and new hire paperwork."))
            ),
            schools = listOf(StarterSchool(name = "Georgia Metro College", degree = "A.A.S., Office Administration", place = "Atlanta, GA", from = 2016, to = 2018)),
            template = ResumeTemplate.Concise, accentHex = "#4F46E5")
    }

    fun hr(): Resume {
        return StarterBuilder.make(
            title = "HR generalist sample", name = "Amanda Collins", headline = "Human Resources Generalist",
            email = "amanda.collins@example.com", phone = "+1 (215) 555-0114", location = "Philadelphia, PA",
            summary = "HR generalist with 6 years of experience across recruiting, onboarding and employee relations for companies of 150 to 600 people. Fair, practical, and focused on making work better for managers and employees alike.",
            skills = listOf(
                Pair("People operations", listOf("Recruiting, onboarding, benefits administration, employee relations, performance cycles, policy updates")),
                Pair("Compliance", listOf("FMLA, ADA, wage and hour basics, I-9 and records, workplace investigations")),
                Pair("Systems", listOf("HRIS platforms, applicant tracking systems, payroll tools, survey tools"))
            ),
            jobs = listOf(
                StarterJob(org = "Liberty Bell Manufacturing", role = "HR generalist", place = "Philadelphia, PA",
                           from = YearMonth(2020, 9), to = null, bullets = listOf(
                    "Support 320 employees on benefits, leave and employee relations questions.",
                    "Reduced time to hire from 45 to 31 days by redesigning interview scheduling.",
                    "Rolled out a new onboarding plan that raised 90-day retention from 78% to 91%.")),
                StarterJob(org = "Keystone Staffing", role = "Recruiter", place = "Philadelphia, PA",
                           from = YearMonth(2018, 1), to = YearMonth(2020, 8), bullets = listOf(
                    "Filled 70+ roles a year across administrative and light industrial jobs.",
                    "Built a referral program that produced 25% of hires."))
            ),
            schools = listOf(StarterSchool(name = "Delaware Valley University", degree = "B.A., Psychology", place = "Philadelphia, PA", from = 2013, to = 2017)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Certifications", items = listOf(
                Pair("PHR, Professional in Human Resources", null)))),
            template = ResumeTemplate.Profile, accentHex = "#BE185D")
    }

    // MARK: Operations

    fun projectManager(): Resume {
        return StarterBuilder.make(
            title = "Project manager sample", name = "Christopher Hayes", headline = "Project Manager, PMP",
            email = "christopher.hayes@example.com", phone = "+1 (612) 555-0129", location = "Minneapolis, MN",
            summary = "PMP-certified project manager with 9 years of experience delivering projects of 100,000 to 3 million dollars on time. Keeps stakeholders informed, spots risks early, and leaves teams clearer and calmer.",
            skills = listOf(
                Pair("Delivery", listOf("Project planning, scope and schedule control, risk management, budgeting, Agile and Waterfall")),
                Pair("Tools", listOf("Jira, Microsoft Project, Smartsheet, Confluence, Excel")),
                Pair("Leadership", listOf("Stakeholder communication, vendor management, facilitation, coaching"))
            ),
            jobs = listOf(
                StarterJob(org = "North Star Insurance", role = "Senior project manager", place = "Minneapolis, MN",
                           from = YearMonth(2020, 6), to = null, bullets = listOf(
                    "Led a 14-month claims system upgrade for 300 users, delivered on time and 4% under budget.",
                    "Cut status meeting time by a third with a weekly one-page report loved by executives.",
                    "Managed 3 project managers and a 2 million dollar portfolio.")),
                StarterJob(org = "Lakeshore Construction", role = "Project coordinator", place = "St. Paul, MN",
                           from = YearMonth(2016, 4), to = YearMonth(2020, 5), bullets = listOf(
                    "Coordinated subcontractors across 12 commercial builds without a major schedule slip.",
                    "Tracked change orders worth 900,000 dollars and kept them documented and approved."))
            ),
            schools = listOf(StarterSchool(name = "Upper Midwest University", degree = "B.S., Business Administration", place = "Minneapolis, MN", from = 2011, to = 2015)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Certifications", items = listOf(
                Pair("Project Management Professional (PMP)", null),
                Pair("Certified ScrumMaster (CSM)", null)))),
            template = ResumeTemplate.Timeline, accentHex = "#1D4ED8")
    }

    fun logistics(): Resume {
        return StarterBuilder.make(
            title = "Logistics coordinator sample", name = "Katherine Doyle", headline = "Logistics Coordinator",
            email = "katherine.doyle@example.com", phone = "+1 (901) 555-0136", location = "Memphis, TN",
            summary = "Logistics coordinator with 6 years of experience in warehousing and freight. Keeps shipments moving, inventory accurate and carriers accountable, even in peak season.",
            skills = listOf(
                Pair("Logistics", listOf("Freight scheduling, inbound and outbound shipping, inventory control, carrier management, routing")),
                Pair("Systems", listOf("Warehouse management systems, ERP, Excel, barcode scanners, shipping software")),
                Pair("Safety", listOf("OSHA standards, forklift certified, cycle counts"))
            ),
            jobs = listOf(
                StarterJob(org = "Riverfront Distribution", role = "Logistics coordinator", place = "Memphis, TN",
                           from = YearMonth(2021, 2), to = null, bullets = listOf(
                    "Schedule 150 inbound and outbound loads a week with 98.5% on-time delivery.",
                    "Cut freight costs 9% by consolidating shipments and renegotiating two carrier rates.",
                    "Led a cycle-count program that raised inventory accuracy from 94% to 99%.")),
                StarterJob(org = "Bluff City Warehousing", role = "Warehouse associate, team lead", place = "Memphis, TN",
                           from = YearMonth(2018, 3), to = YearMonth(2021, 1), bullets = listOf(
                    "Led a shift of 12 and trained 20 new hires on safety and scanning.",
                    "Reduced picking errors by 30% with a simple double-check routine."))
            ),
            schools = listOf(StarterSchool(name = "Mid-South Community College", degree = "A.A.S., Supply Chain Management", place = "Memphis, TN", from = 2016, to = 2018)),
            template = ResumeTemplate.Concise, accentHex = "#15803D")
    }

    // MARK: Hospitality, trades, creative, engineering, entry level

    fun chef(): Resume {
        return StarterBuilder.make(
            title = "Sous chef sample", name = "Marcus Bell", headline = "Sous Chef",
            email = "marcus.bell@example.com", phone = "+1 (504) 555-0147", location = "New Orleans, LA",
            summary = "Sous chef with 9 years in fast, high-volume kitchens. Runs a clean line, controls food costs, and develops cooks while keeping every plate consistent.",
            skills = listOf(
                Pair("Kitchen", listOf("Line management, menu development, prep planning, sauces, grill and saute, plating")),
                Pair("Management", listOf("Food cost control, ordering, scheduling, staff training, inventory")),
                Pair("Safety", listOf("ServSafe Food Protection Manager, HACCP, allergen handling"))
            ),
            jobs = listOf(
                StarterJob(org = "The Magnolia Table", role = "Sous chef", place = "New Orleans, LA",
                           from = YearMonth(2020, 10), to = null, bullets = listOf(
                    "Run the line for 180 covers on busy nights and manage a team of 11 cooks.",
                    "Reduced food cost from 34% to 29% with better portioning and ordering.",
                    "Developed 3 seasonal menus, including the best-selling dish of 2025.")),
                StarterJob(org = "Canal Street Bistro", role = "Line cook, then lead line cook", place = "New Orleans, LA",
                           from = YearMonth(2016, 5), to = YearMonth(2020, 9), bullets = listOf(
                    "Promoted in 18 months to lead the sauté station.",
                    "Trained 15 new cooks on recipes, timing and kitchen safety."))
            ),
            schools = listOf(StarterSchool(name = "Crescent City Culinary Institute", degree = "A.A.S., Culinary Arts", place = "New Orleans, LA", from = 2014, to = 2016)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Certifications", items = listOf(
                Pair("ServSafe Food Protection Manager", null)))),
            template = ResumeTemplate.Elegant, accentHex = "#78350F")
    }

    fun electrician(): Resume {
        return StarterBuilder.make(
            title = "Electrician sample", name = "Brandon Cole", headline = "Licensed Journeyman Electrician",
            email = "brandon.cole@example.com", phone = "+1 (615) 555-0158", location = "Nashville, TN",
            summary = "Licensed journeyman electrician with 8 years of residential and light commercial experience. Works safely, reads blueprints, finishes jobs cleanly and explains the work to customers in plain terms.",
            skills = listOf(
                Pair("Electrical", listOf("Wiring, panel upgrades, lighting, troubleshooting, conduit bending, blueprint reading, National Electrical Code")),
                Pair("Tools and safety", listOf("Multimeters, power tools, lockout and tagout, OSHA 10, fall protection")),
                Pair("Work habits", listOf("On time, tidy sites, clear estimates, mentoring apprentices"))
            ),
            jobs = listOf(
                StarterJob(org = "Cumberland Electric Co.", role = "Journeyman electrician", place = "Nashville, TN",
                           from = YearMonth(2021, 4), to = null, bullets = listOf(
                    "Complete 8 to 10 service calls and installs a week with a 4.9 out of 5 customer rating.",
                    "Led wiring for 25 new homes, passing inspection the first time on 24 of them.",
                    "Train and supervise 2 apprentices.")),
                StarterJob(org = "Volunteer State Builders", role = "Apprentice electrician", place = "Franklin, TN",
                           from = YearMonth(2018, 3), to = YearMonth(2021, 3), bullets = listOf(
                    "Completed 8,000 hours of on-the-job training and 576 classroom hours.",
                    "Installed lighting and power for retail build-outs up to 12,000 square feet."))
            ),
            schools = listOf(StarterSchool(name = "Nashville Trades Institute", degree = "Electrical Apprenticeship Program", place = "Nashville, TN", from = 2015, to = 2018)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Licenses and training", items = listOf(
                Pair("Journeyman Electrician License, Tennessee", null),
                Pair("OSHA 10-Hour Construction Safety", null)))),
            template = ResumeTemplate.Plain, accentHex = "#CA8A04")
    }

    fun designer(): Resume {
        return StarterBuilder.make(
            title = "Graphic designer sample", name = "Natalie Brooks", headline = "Graphic Designer",
            email = "natalie.brooks@example.com", phone = "+1 (503) 555-0163", location = "Portland, OR",
            links = listOf(Pair("Portfolio", "https://portfolio.example.com")),
            summary = "Graphic designer with 6 years of experience in brand identity, packaging and print. Turns messy briefs into clear, memorable visuals and collaborates easily with writers, printers and founders.",
            skills = listOf(
                Pair("Design", listOf("Brand identity, logo design, packaging, print layout, typography, illustration, social graphics")),
                Pair("Tools", listOf("Adobe Illustrator, Photoshop, InDesign, Figma, Procreate")),
                Pair("Working style", listOf("Client presentations, feedback rounds, working with printers, meeting deadlines"))
            ),
            jobs = listOf(
                StarterJob(org = "Foxglove Studio", role = "Graphic designer", place = "Portland, OR",
                           from = YearMonth(2021, 1), to = null, bullets = listOf(
                    "Designed identities and packaging for 30+ small food and beverage brands.",
                    "Redesigned a tea brand's packaging, helping it enter 120 new stores.",
                    "Manage print production, cutting reprint costs by 20% with tighter proofing.")),
                StarterJob(org = "Alder and Ash Print Shop", role = "Junior designer", place = "Portland, OR",
                           from = YearMonth(2018, 6), to = YearMonth(2020, 12), bullets = listOf(
                    "Produced posters, menus and wedding stationery for 200+ customers.",
                    "Created a template library that cut turnaround time from 5 days to 2."))
            ),
            schools = listOf(StarterSchool(name = "Pacific Arts College", degree = "B.F.A., Graphic Design", place = "Portland, OR", from = 2014, to = 2018)),
            template = ResumeTemplate.Profile, accentHex = "#DB2777")
    }

    fun mechanicalEngineer(): Resume {
        return StarterBuilder.make(
            title = "Mechanical engineer sample", name = "Benjamin Clarke", headline = "Mechanical Engineer",
            email = "benjamin.clarke@example.com", phone = "+1 (313) 555-0175", location = "Detroit, MI",
            summary = "Mechanical engineer with 6 years of experience designing and testing components for automotive and industrial equipment. Strong in CAD, root-cause analysis and working with suppliers to hit cost and quality targets.",
            skills = listOf(
                Pair("Engineering", listOf("Product design, GD&T, finite element analysis, prototyping, root-cause analysis, design for manufacturing")),
                Pair("Software", listOf("SolidWorks, AutoCAD, ANSYS, MATLAB, Excel, Windchill PLM")),
                Pair("Quality", listOf("FMEA, 8D problem solving, test planning, supplier quality, ISO 9001"))
            ),
            jobs = listOf(
                StarterJob(org = "Great Lakes Drivetrain", role = "Mechanical design engineer", place = "Detroit, MI",
                           from = YearMonth(2021, 7), to = null, bullets = listOf(
                    "Redesigned a gearbox housing, cutting part weight by 12% and cost by 8% per unit.",
                    "Run validation tests on 15+ prototypes a year and document results for customer approval.",
                    "Led a root-cause analysis that cut warranty returns on a pump assembly by 40%.")),
                StarterJob(org = "Motor City Components", role = "Associate engineer", place = "Warren, MI",
                           from = YearMonth(2018, 6), to = YearMonth(2021, 6), bullets = listOf(
                    "Produced CAD drawings and tolerance stacks for 60 production parts.",
                    "Worked with suppliers to bring the defect rate on a bracket from 2.4% to 0.5%."))
            ),
            schools = listOf(StarterSchool(name = "Michigan Technical University", degree = "B.S., Mechanical Engineering", place = "Detroit, MI", from = 2014, to = 2018)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Certifications", items = listOf(
                Pair("Engineer in Training (EIT)", null),
                Pair("Certified SolidWorks Professional", null)))),
            template = ResumeTemplate.Classic, accentHex = "#374151")
    }

    fun graduate(): Resume {
        return StarterBuilder.make(
            title = "Recent graduate sample", name = "Tyler Evans", headline = "Recent Business Graduate",
            email = "tyler.evans@example.com", phone = "+1 (608) 555-0181", location = "Madison, WI",
            summary = "Recent business graduate with two internships, a leadership role in a student organization and strong communication skills. Eager to learn quickly, take ownership and contribute to a team from day one.",
            skills = listOf(
                Pair("Skills", listOf("Excel, PowerPoint, Google Workspace, customer service, public speaking, teamwork, basic data analysis")),
                Pair("Languages", listOf("English (native), Spanish (conversational)"))
            ),
            jobs = listOf(
                StarterJob(org = "Badger Credit Union", role = "Operations intern", place = "Madison, WI",
                           from = YearMonth(2025, 6), to = YearMonth(2025, 8), bullets = listOf(
                    "Updated 1,200 member records and reduced data errors found in audits by 20%.",
                    "Created an Excel tracker for loan paperwork that the team still uses.")),
                StarterJob(org = "Capitol Square Coffee", role = "Barista and shift lead (part time)", place = "Madison, WI",
                           from = YearMonth(2022, 9), to = YearMonth(2025, 5), bullets = listOf(
                    "Served up to 150 customers per shift while balancing school full time.",
                    "Trained 6 new employees and built the weekly shift schedule."))
            ),
            schools = listOf(StarterSchool(name = "University of the Lakes", degree = "B.B.A., Business Administration, GPA 3.6", place = "Madison, WI", from = 2022, to = 2026)),
            extras = listOf(StarterExtra(kind = SectionKind.Achievements, title = "Activities and honors", items = listOf(
                Pair("Treasurer, Business Students Association", "Managed a 4,000 dollar yearly budget"),
                Pair("Dean's List, 6 semesters", null)))),
            template = ResumeTemplate.Spotlight, accentHex = "#16A34A")
    }
}
