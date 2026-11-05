-- ============================================================
-- 📁 FILE 10: GLOBAL CATEGORIES DATA
-- ============================================================

INSERT INTO public.categories (user_id, category_for, category_type, sub_types, description, color, icon, is_global)
VALUES
-- ============================================================
-- 🎯 LONG GOAL CATEGORIES (6)
-- ============================================================
(NULL, 'long_goal', 'Health & Wellness',
('{"items": ["Weight Loss","Muscle Building","Mental Health","Quit Addiction","Better Sleep","Stress Management"]}')::jsonb,
'Long-term health transformation goals', '#43cea2', '💪', TRUE),

(NULL, 'long_goal', 'Career Growth',
('{"items": ["Promotion","Career Switch","Start Business","Build Portfolio","Leadership","Side Hustle"]}')::jsonb,
'Professional advancement and career milestones', '#ff6b6b', '🚀', TRUE),

(NULL, 'long_goal', 'Education',
('{"items": ["Degree","Certification","Master Skill","Learn Language","Research","Professional License"]}')::jsonb,
'Educational achievements and learning mastery', '#4facfe', '🎓', TRUE),

(NULL, 'long_goal', 'Financial Freedom',
('{"items": ["Emergency Fund","Debt Free","Buy Home","Retirement","Investment Portfolio","Passive Income"]}')::jsonb,
'Long-term financial security goals', '#f7971e', '💎', TRUE),

(NULL, 'long_goal', 'Personal Growth',
('{"items": ["Confidence","Communication","Emotional Intelligence","Mindfulness","Self-Discipline","Life Balance"]}')::jsonb,
'Self-improvement and character development', '#a855f7', '🌱', TRUE),

(NULL, 'long_goal', 'Relationships',
('{"items": ["Find Partner","Improve Marriage","Better Parent","Strengthen Friendships","Family Bonds","Social Skills"]}')::jsonb,
'Building meaningful connections', '#ec4899', '❤️', TRUE),

-- ============================================================
-- 🪣 BUCKET LIST CATEGORIES (5)
-- ============================================================
(NULL, 'bucket', 'Travel & Adventure',
('{"items": ["Countries","Road Trips","Backpacking","Luxury Travel","Solo Travel","Cultural Immersion"]}')::jsonb,
'Dream destinations and travel experiences', '#00d2d3', '✈️', TRUE),

(NULL, 'bucket', 'Life Experiences',
('{"items": ["Skydiving","Scuba Diving","Marathon","Concert","Festival","Extreme Sports"]}')::jsonb,
'Once-in-a-lifetime adventures and thrills', '#ff9f43', '🎢', TRUE),

(NULL, 'bucket', 'Creative Dreams',
('{"items": ["Write Book","Learn Instrument","Create Art","Start Podcast","Make Film","Design App"]}')::jsonb,
'Artistic and creative aspirations', '#f368e0', '🎨', TRUE),

(NULL, 'bucket', 'Achievements',
('{"items": ["Public Speaking","Publish Work","Win Competition","Get Featured","Build Community","Mentor Others"]}')::jsonb,
'Recognition and accomplishment goals', '#ffd700', '🏆', TRUE),

(NULL, 'bucket', 'Lifestyle Dreams',
('{"items": ["Dream Home","Dream Car","Minimalism","Digital Nomad","Early Retirement","Philanthropy"]}')::jsonb,
'Ideal lifestyle and living aspirations', '#26de81', '🏡', TRUE),

-- ============================================================
-- 📅 DAILY TASK CATEGORIES (5)
-- ============================================================
(NULL, 'day_task', 'Morning Routine',
('{"items": ["Wake Up Early","Meditation","Exercise","Journaling","Healthy Breakfast","Plan Day"]}')::jsonb,
'Start your day right with morning habits', '#ffeaa7', '🌅', TRUE),

(NULL, 'day_task', 'Work & Focus',
('{"items": ["Deep Work","Meetings","Emails","Reports","Collaboration","Learning"]}')::jsonb,
'Daily work tasks and professional duties', '#74b9ff', '💼', TRUE),

(NULL, 'day_task', 'Daily Health',
('{"items": ["Workout","10K Steps","Drink Water","Healthy Meals","Vitamins","Stretch"]}')::jsonb,
'Daily health and fitness activities', '#55efc4', '🏃', TRUE),

(NULL, 'day_task', 'Evening Routine',
('{"items": ["Review Day","Prepare Tomorrow","Family Time","Wind Down","Limit Screens","Sleep Prep"]}')::jsonb,
'End your day with intentional habits', '#b8b5ff', '🌙', TRUE),

(NULL, 'day_task', 'Self-Care',
('{"items": ["Mindfulness","Reading","Gratitude","Hobby Time","Social Connection","Rest"]}')::jsonb,
'Daily mental wellness and self-care', '#fd79a8', '🧘', TRUE),

-- ============================================================
-- 📆 WEEKLY TASK CATEGORIES (4)
-- ============================================================
(NULL, 'weekly_task', 'Home Management',
('{"items": ["Deep Cleaning","Laundry","Grocery Shopping","Meal Prep","Organize","Maintenance"]}')::jsonb,
'Weekly household chores and home care', '#fad0c4', '🏠', TRUE),

(NULL, 'weekly_task', 'Weekly Review',
('{"items": ["Goal Review","Budget Check","Calendar Planning","Progress Assessment","Adjust Plans","Celebrate Wins"]}')::jsonb,
'Weekly planning and reflection sessions', '#a29bfe', '📊', TRUE),

(NULL, 'weekly_task', 'Social & Family',
('{"items": ["Family Dinner","Friend Meetup","Date Night","Call Parents","Community Event","Group Activity"]}')::jsonb,
'Weekly social connections and quality time', '#ff7675', '👨‍👩‍👧‍👦', TRUE),

(NULL, 'weekly_task', 'Weekly Growth',
('{"items": ["Course Progress","Book Reading","Skill Practice","Side Project","Content Creation","Networking"]}')::jsonb,
'Weekly learning and development activities', '#00cec9', '📈', TRUE);


-- ============================================================
-- 👥 COMMUNITY CATEGORIES (16)
-- ============================================================
INSERT INTO public.categories (user_id, category_for, category_type, sub_types, description, color, icon, is_global)
VALUES
(NULL, 'community', 'Travel & Adventure',
('{"items": ["Backpacking","Road Trips","Cultural Exchange","Solo Travel","Luxury Travel","Digital Nomad"]}')::jsonb,
'Community travel experiences and adventures', '#FF6B6B', '✈️', TRUE),

(NULL, 'community', 'Food & Cooking',
('{"items": ["Recipe Sharing","Meal Prep","Restaurant Reviews","Baking","Vegan Cooking","Wine Tasting"]}')::jsonb,
'Culinary experiences and food lovers community', '#FFB347', '🍳', TRUE),

(NULL, 'community', 'Arts & Creativity',
('{"items": ["Painting","Photography","Writing","Music","DIY Crafts","Digital Art"]}')::jsonb,
'Creative expression and artistic collaboration', '#9B59B6', '🎨', TRUE),

(NULL, 'community', 'Sports & Recreation',
('{"items": ["Running","Cycling","Yoga","Team Sports","Hiking","Swimming"]}')::jsonb,
'Active lifestyle and recreational activities', '#3498DB', '⚽', TRUE),

(NULL, 'community', 'Learning & Education',
('{"items": ["Book Club","Language Learning","Online Courses","Workshops","Mentorship","Study Groups"]}')::jsonb,
'Community learning and skill development', '#2ECC71', '📚', TRUE),

(NULL, 'community', 'Technology & Innovation',
('{"items": ["Coding","AI & ML","Blockchain","Gadgets","Startups","Tech News"]}')::jsonb,
'Tech enthusiasts and innovation community', '#34495E', '💻', TRUE),

(NULL, 'community', 'Parenting & Family',
('{"items": ["New Parents","Toddler Activities","School Age","Teenagers","Family Events","Parenting Tips"]}')::jsonb,
'Family life and parenting support community', '#E84342', '👨‍👩‍👧', TRUE),

(NULL, 'community', 'Sustainability & Environment',
('{"items": ["Zero Waste","Gardening","Recycling","Green Energy","Conservation","Eco Products"]}')::jsonb,
'Eco-conscious living and environmental action', '#27AE60', '🌱', TRUE),

-- ============================================================
-- 🏘️ LOCAL COMMUNITY CATEGORIES (4)
-- ============================================================
(NULL, 'community', 'Local Events',
('{"items": ["Concerts","Festivals","Markets","Meetups","Workshops","Networking"]}')::jsonb,
'Local community events and gatherings', '#F39C12', '📅', TRUE),

(NULL, 'community', 'Neighborhood Watch',
('{"items": ["Safety Alerts","Lost & Found","Community Patrol","Emergency Prep","Crime Prevention","Security Tips"]}')::jsonb,
'Community safety and neighborhood support', '#C0392B', '🚓', TRUE),

(NULL, 'community', 'Volunteering',
('{"items": ["Charity Work","Mentoring","Fundraising","Animal Rescue","Elder Care","Community Cleanup"]}')::jsonb,
'Giving back to the community through volunteering', '#16A085', '🤝', TRUE),

(NULL, 'community', 'Local Business',
('{"items": ["Shop Local","Small Business","Services","Recommendations","Reviews","Deals"]}')::jsonb,
'Supporting and discovering local businesses', '#2980B9', '🏪', TRUE),

-- ============================================================
-- 💬 SOCIAL COMMUNITY CATEGORIES (4)
-- ============================================================
(NULL, 'community', 'Hobbies & Interests',
('{"items": ["Gaming","Gardening","Pets","Collecting","Board Games","Photography"]}')::jsonb,
'Connect with people who share your hobbies', '#8E44AD', '🎮', TRUE),

(NULL, 'community', 'Support Groups',
('{"items": ["Mental Health","Grief Support","Addiction Recovery","Chronic Illness","Caregivers","Anxiety Support"]}')::jsonb,
'Peer support and safe space communities', '#E67E22', '💚', TRUE),

(NULL, 'community', 'Dating & Relationships',
('{"items": ["Dating Tips","Relationship Advice","Friendship","Marriage","Breakups","Dating Safety"]}')::jsonb,
'Navigating relationships and dating community', '#E91E63', '💑', TRUE),

(NULL, 'community', 'Spirituality & Faith',
('{"items": ["Meditation","Prayer Groups","Religious Studies","Mindfulness","Retreats","Spiritual Growth"]}')::jsonb,
'Spiritual and faith-based community connections', '#9B59B6', '🕊️', TRUE);



-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Global Categories Data Ready';
END $$;
