-- ============================================
-- IRON LADY DASHBOARD - CLEAN SLATE SCHEMA
-- ============================================
-- RUN THIS TO RESET YOUR DATABASE AND FIX ALL ERRORS
-- This will delete existing tables and recreate them correctly.

-- 1. Drop existing objects to avoid "Already Exists" errors
DROP TABLE IF EXISTS automation_logs CASCADE;
DROP TABLE IF EXISTS success_stories CASCADE;
DROP FUNCTION IF EXISTS update_updated_at_column CASCADE;
DROP FUNCTION IF EXISTS log_success_story_changes CASCADE;

-- 2. Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 3. Create Success Stories Table
CREATE TABLE success_stories (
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

-- 4. Add Constraints & Indexes
ALTER TABLE success_stories 
ADD CONSTRAINT check_salary_increase 
CHECK (new_salary > old_salary);

CREATE INDEX idx_success_stories_created_at ON success_stories(created_at DESC);

-- 5. Create Automation Logs Table
CREATE TABLE automation_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    story_id UUID REFERENCES success_stories(id) ON DELETE CASCADE,
    action_type VARCHAR(100) NOT NULL,
    status VARCHAR(50) NOT NULL,
    message TEXT,
    metadata JSONB,
    timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_automation_logs_timestamp ON automation_logs(timestamp DESC);

-- 6. Create Views (Drop first if needed)
DROP VIEW IF EXISTS roi_summary;
CREATE OR REPLACE VIEW roi_summary AS
SELECT 
    COUNT(*) as total_success_stories,
    COALESCE(SUM(new_salary - old_salary), 0) as total_salary_hikes,
    COALESCE(AVG(new_salary - old_salary), 0) as avg_salary_hike,
    SUM(CASE WHEN email_sent = TRUE THEN 1 ELSE 0 END) as emails_sent,
    SUM(CASE WHEN approved = TRUE THEN 1 ELSE 0 END) as approved_stories
FROM success_stories;

DROP VIEW IF EXISTS recent_activity;
CREATE OR REPLACE VIEW recent_activity AS
SELECT 
    al.id, al.action_type, al.status, al.message, al.timestamp, ss.name as student_name
FROM automation_logs al
LEFT JOIN success_stories ss ON al.story_id = ss.id
ORDER BY al.timestamp DESC
LIMIT 50;

-- 7. Automated Triggers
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

CREATE OR REPLACE FUNCTION log_success_story_changes()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO automation_logs (story_id, action_type, status, message)
        VALUES (NEW.id, 'DATA_SAVED', 'SUCCESS', 'New success story created');
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.ai_summary IS NULL AND NEW.ai_summary IS NOT NULL THEN
            INSERT INTO automation_logs (story_id, action_type, status, message)
            VALUES (NEW.id, 'AI_PROCESSING', 'SUCCESS', 'AI summary generated');
        END IF;
        IF OLD.email_sent = FALSE AND NEW.email_sent = TRUE THEN
            INSERT INTO automation_logs (story_id, action_type, status, message)
            VALUES (NEW.id, 'EMAIL_SENT', 'SUCCESS', 'Notification email sent to student');
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER log_success_stories_changes
    AFTER INSERT OR UPDATE ON success_stories
    FOR EACH ROW
    EXECUTE FUNCTION log_success_story_changes();

-- 8. Row Level Security (RLS)
ALTER TABLE success_stories ENABLE ROW LEVEL SECURITY;
ALTER TABLE automation_logs ENABLE ROW LEVEL SECURITY;

-- Allow everything for now to ensure dashboard works freely
CREATE POLICY "Allow anonymous access info" ON success_stories FOR ALL USING (true);
CREATE POLICY "Allow anonymous access logs" ON automation_logs FOR ALL USING (true);

-- 9. Insert Sample Data for Instant Verification
INSERT INTO success_stories (name, email, old_salary, new_salary, tactical_maneuver, raw_notes, ai_summary, email_sent, approved)
VALUES 
    ('Priya Sharma', 'priya@test.com', 500000, 1200000, 'Shameless Pitching', 'Negotiated hard', 'Mock AI Summary for Priya', TRUE, TRUE);
