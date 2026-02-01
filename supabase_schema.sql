-- ============================================
-- Iron Lady Success Stories Database Schema
-- ============================================
-- Copy and paste this into your Supabase SQL Editor

-- Enable UUID extension if not already enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================
-- 1. Success Stories Table
-- ============================================
CREATE TABLE IF NOT EXISTS success_stories (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    email VARCHAR(255) NOT NULL,
    old_salary DECIMAL(12, 2) NOT NULL,
    new_salary DECIMAL(12, 2) NOT NULL,
    tactical_maneuver VARCHAR(500) NOT NULL,
    raw_notes TEXT,
    ai_summary TEXT,
    email_sent BOOLEAN DEFAULT FALSE,
    approved BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Add check constraint to ensure new salary is greater than old salary
ALTER TABLE success_stories 
ADD CONSTRAINT check_salary_increase 
CHECK (new_salary > old_salary);

-- Create index for faster queries
CREATE INDEX idx_success_stories_created_at ON success_stories(created_at DESC);
CREATE INDEX idx_success_stories_email_sent ON success_stories(email_sent);
CREATE INDEX idx_success_stories_approved ON success_stories(approved);

-- ============================================
-- 2. Automation Logs Table
-- ============================================
CREATE TABLE IF NOT EXISTS automation_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    story_id UUID REFERENCES success_stories(id) ON DELETE CASCADE,
    action_type VARCHAR(100) NOT NULL, -- 'AI_PROCESSING', 'EMAIL_SENT', 'DATA_SAVED', 'APPROVED'
    status VARCHAR(50) NOT NULL, -- 'SUCCESS', 'FAILED', 'PENDING'
    message TEXT,
    metadata JSONB,
    timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create index for faster log queries
CREATE INDEX idx_automation_logs_story_id ON automation_logs(story_id);
CREATE INDEX idx_automation_logs_timestamp ON automation_logs(timestamp DESC);
CREATE INDEX idx_automation_logs_action_type ON automation_logs(action_type);

-- ============================================
-- 3. Automated Trigger: Update timestamp
-- ============================================
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_success_stories_updated_at
    BEFORE UPDATE ON success_stories
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- ============================================
-- 4. Automated Trigger: Log all changes
-- ============================================
CREATE OR REPLACE FUNCTION log_success_story_changes()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO automation_logs (story_id, action_type, status, message)
        VALUES (NEW.id, 'DATA_SAVED', 'SUCCESS', 'New success story created');
    ELSIF TG_OP = 'UPDATE' THEN
        -- Log when AI summary is generated
        IF OLD.ai_summary IS NULL AND NEW.ai_summary IS NOT NULL THEN
            INSERT INTO automation_logs (story_id, action_type, status, message)
            VALUES (NEW.id, 'AI_PROCESSING', 'SUCCESS', 'AI summary generated');
        END IF;
        
        -- Log when email is sent
        IF OLD.email_sent = FALSE AND NEW.email_sent = TRUE THEN
            INSERT INTO automation_logs (story_id, action_type, status, message)
            VALUES (NEW.id, 'EMAIL_SENT', 'SUCCESS', 'Notification email sent to student');
        END IF;
        
        -- Log when story is approved
        IF OLD.approved = FALSE AND NEW.approved = TRUE THEN
            INSERT INTO automation_logs (story_id, action_type, status, message)
            VALUES (NEW.id, 'APPROVED', 'SUCCESS', 'Success story approved');
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER log_success_stories_changes
    AFTER INSERT OR UPDATE ON success_stories
    FOR EACH ROW
    EXECUTE FUNCTION log_success_story_changes();

-- ============================================
-- 5. Row Level Security (RLS) Policies
-- ============================================
-- Enable RLS
ALTER TABLE success_stories ENABLE ROW LEVEL SECURITY;
ALTER TABLE automation_logs ENABLE ROW LEVEL SECURITY;

-- Policy: Allow anonymous read access (for dashboard viewing)
CREATE POLICY "Allow anonymous read access" 
ON success_stories FOR SELECT 
USING (true);

-- Policy: Allow anonymous insert (for staff adding stories)
CREATE POLICY "Allow anonymous insert" 
ON success_stories FOR INSERT 
WITH CHECK (true);

-- Policy: Allow anonymous update (for AI summary and email status)
CREATE POLICY "Allow anonymous update" 
ON success_stories FOR UPDATE 
USING (true);

-- Policy: Allow read access to automation logs
CREATE POLICY "Allow read access to logs" 
ON automation_logs FOR SELECT 
USING (true);

-- Policy: Allow insert to automation logs
CREATE POLICY "Allow insert to logs" 
ON automation_logs FOR INSERT 
WITH CHECK (true);

-- ============================================
-- 6. Helpful Views for Dashboard
-- ============================================
-- View: ROI Summary
CREATE OR REPLACE VIEW roi_summary AS
SELECT 
    COUNT(*) as total_success_stories,
    SUM(new_salary - old_salary) as total_salary_hikes,
    AVG(new_salary - old_salary) as avg_salary_hike,
    SUM(CASE WHEN email_sent = TRUE THEN 1 ELSE 0 END) as emails_sent,
    SUM(CASE WHEN approved = TRUE THEN 1 ELSE 0 END) as approved_stories
FROM success_stories;

-- View: Recent Activity (for Automation Status Feed)
CREATE OR REPLACE VIEW recent_activity AS
SELECT 
    al.id,
    al.action_type,
    al.status,
    al.message,
    al.timestamp,
    ss.name as student_name
FROM automation_logs al
LEFT JOIN success_stories ss ON al.story_id = ss.id
ORDER BY al.timestamp DESC
LIMIT 50;

-- ============================================
-- 7. Sample Data (Optional - for testing)
-- ============================================
-- Uncomment to insert sample data

/*
INSERT INTO success_stories (name, email, old_salary, new_salary, tactical_maneuver, raw_notes, ai_summary, email_sent, approved)
VALUES 
    ('Priya Sharma', 'priya@example.com', 500000, 1200000, 'Shameless Pitching + Strategic Negotiation', 
     'I was stuck at ₹5L for 3 years. After Iron Lady training, I pitched myself to 5 companies and got 3 offers. Used Business Warfare tactics to negotiate.',
     'Priya Sharma transformed her career using Iron Lady''s Business Warfare methodology. After mastering Shameless Pitching, she secured 3 competitive offers within weeks. Her strategic negotiation tactics resulted in a 140% salary increase from ₹5L to ₹12L.',
     TRUE, TRUE),
    
    ('Anjali Mehta', 'anjali@example.com', 800000, 1500000, 'Value Stacking + Iron Protocol', 
     'Applied Iron Protocol framework to showcase my hidden wins. Documented all revenue impact. Got promoted within 4 months.',
     'Anjali Mehta leveraged the Iron Protocol to quantify her business impact systematically. By stacking her value propositions with data-driven wins, she accelerated her promotion timeline. Her salary jumped from ₹8L to ₹15L through strategic self-positioning.',
     TRUE, TRUE),
    
    ('Kavya Iyer', 'kavya@example.com', 600000, 950000, 'Board Room Presence + Strategic Alliances', 
     'Learned to speak in Board Rooms without second-guessing myself. Built alliances with key decision makers. Applied for leadership role and got it.',
     'Kavya Iyer mastered Board Room Presence through Iron Lady''s confidence framework. She strategically built executive alliances and positioned herself for leadership. Her tactical approach resulted in a ₹3.5L hike and a C-suite role.',
     FALSE, FALSE);
*/

-- ============================================
-- Verification Queries
-- ============================================
-- Run these after inserting data to verify everything works

-- Check total ROI
-- SELECT * FROM roi_summary;

-- Check recent activity
-- SELECT * FROM recent_activity;

-- Count stories by status
-- SELECT 
--     COUNT(*) FILTER (WHERE email_sent = TRUE) as with_email,
--     COUNT(*) FILTER (WHERE email_sent = FALSE) as without_email,
--     COUNT(*) FILTER (WHERE approved = TRUE) as approved,
--     COUNT(*) as total
-- FROM success_stories;
