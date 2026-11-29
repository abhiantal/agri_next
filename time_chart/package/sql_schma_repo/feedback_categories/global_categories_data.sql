-- ============================================================
-- 📁 FILE 10: GLOBAL CATEGORIES DATA
-- Idempotent global seed: skips existing (is_global, category_for, lower(category_type))
-- ============================================================

INSERT INTO public.categories (user_id, category_for, category_type, sub_types, description, color, icon, is_global)
SELECT v.user_id::UUID, v.category_for, v.category_type, v.sub_types::jsonb, v.description, v.color, v.icon, v.is_global
FROM (
    VALUES
    -- 🎯 LONG GOAL CATEGORIES (6)
    (NULL, 'long_goal', 'Health & Wellness', '{"items": ["Weight Loss","Muscle Building","Mental Health","Quit Addiction","Better Sleep","Stress Management"]}', 'Long-term health transformation goals', '#43cea2', '💪', TRUE),
    (NULL, 'long_goal', 'Career Growth', '{"items": ["Promotion","Career Switch","Start Business","Build Portfolio","Leadership","Side Hustle"]}', 'Professional advancement and career milestones', '#ff6b6b', '🚀', TRUE),
    (NULL, 'long_goal', 'Education', '{"items": ["Degree","Certification","Master Skill","Learn Language","Research","Professional License"]}', 'Educational achievements and learning mastery', '#4facfe', '🎓', TRUE),
    (NULL, 'long_goal', 'Financial Freedom', '{"items": ["Emergency Fund","Debt Free","Buy Home","Retirement","Investment Portfolio","Passive Income"]}', 'Long-term financial security goals', '#f7971e', '💎', TRUE),
    (NULL, 'long_goal', 'Personal Growth', '{"items": ["Confidence","Communication","Emotional Intelligence","Mindfulness","Self-Discipline","Life Balance"]}', 'Self-improvement and character development', '#a855f7', '🌱', TRUE),
    (NULL, 'long_goal', 'Relationships', '{"items": ["Find Partner","Improve Marriage","Better Parent","Strengthen Friendships","Family Bonds","Social Skills"]}', 'Building meaningful connections', '#ec4899', '❤️', TRUE),

    -- 🪣 BUCKET LIST CATEGORIES (5)
    (NULL, 'bucket', 'Travel & Adventure', '{"items": ["Countries","Road Trips","Backpacking","Luxury Travel","Solo Travel","Cultural Immersion"]}', 'Dream destinations and travel experiences', '#00d2d3', '✈️', TRUE),
    (NULL, 'bucket', 'Life Experiences', '{"items": ["Skydiving","Scuba Diving","Marathon","Concert","Festival","Extreme Sports"]}', 'Once-in-a-lifetime adventures and thrills', '#ff9f43', '🎢', TRUE),
    (NULL, 'bucket', 'Creative Dreams', '{"items": ["Write Book","Learn Instrument","Create Art","Start Podcast","Make Film","Design App"]}', 'Artistic and creative aspirations', '#f368e0', '🎨', TRUE),
    (NULL, 'bucket', 'Achievements', '{"items": ["Public Speaking","Publish Work","Win Competition","Get Featured","Build Community","Mentor Others"]}', 'Recognition and accomplishment goals', '#ffd700', '🏆', TRUE),
    (NULL, 'bucket', 'Lifestyle Dreams', '{"items": ["Dream Home","Dream Car","Minimalism","Digital Nomad","Early Retirement","Philanthropy"]}', 'Ideal lifestyle and living aspirations', '#26de81', '🏡', TRUE),

    -- 📅 DAILY TASK CATEGORIES (5)
    (NULL, 'day_task', 'Morning Routine', '{"items": ["Wake Up Early","Meditation","Exercise","Journaling","Healthy Breakfast","Plan Day"]}', 'Start your day right with morning habits', '#ffeaa7', '🌅', TRUE),
    (NULL, 'day_task', 'Work & Focus', '{"items": ["Deep Work","Meetings","Emails","Reports","Collaboration","Learning"]}', 'Daily work tasks and professional duties', '#74b9ff', '💼', TRUE),
    (NULL, 'day_task', 'Daily Health', '{"items": ["Workout","10K Steps","Drink Water","Healthy Meals","Vitamins","Stretch"]}', 'Daily health and fitness activities', '#55efc4', '🏃', TRUE),
    (NULL, 'day_task', 'Evening Routine', '{"items": ["Review Day","Prepare Tomorrow","Family Time","Wind Down","Limit Screens","Sleep Prep"]}', 'End your day with intentional habits', '#b8b5ff', '🌙', TRUE),
    (NULL, 'day_task', 'Self-Care', '{"items": ["Mindfulness","Reading","Gratitude","Hobby Time","Social Connection","Rest"]}', 'Daily mental wellness and self-care', '#fd79a8', '🧘', TRUE),

    -- 📆 WEEKLY TASK CATEGORIES (4)
    (NULL, 'weekly_task', 'Home Management', '{"items": ["Deep Cleaning","Laundry","Grocery Shopping","Meal Prep","Organize","Maintenance"]}', 'Weekly household chores and home care', '#fad0c4', '🏠', TRUE),
    (NULL, 'weekly_task', 'Weekly Review', '{"items": ["Goal Review","Budget Check","Calendar Planning","Progress Assessment","Adjust Plans","Celebrate Wins"]}', 'Weekly planning and reflection sessions', '#a29bfe', '📊', TRUE),
    (NULL, 'weekly_task', 'Social & Family', '{"items": ["Family Dinner","Friend Meetup","Date Night","Call Parents","Community Event","Group Activity"]}', 'Weekly social connections and quality time', '#ff7675', '👨‍👩‍👧‍👦', TRUE),
    (NULL, 'weekly_task', 'Weekly Growth', '{"items": ["Course Progress","Book Reading","Skill Practice","Side Project","Content Creation","Networking"]}', 'Weekly learning and development activities', '#00cec9', '📈', TRUE),

    -- 👥 COMMUNITY CATEGORIES (16)
    (NULL, 'community', 'Travel & Adventure', '{"items": ["Backpacking","Road Trips","Cultural Exchange","Solo Travel","Luxury Travel","Digital Nomad"]}', 'Community travel experiences and adventures', '#FF6B6B', '✈️', TRUE),
    (NULL, 'community', 'Food & Cooking', '{"items": ["Recipe Sharing","Meal Prep","Restaurant Reviews","Baking","Vegan Cooking","Wine Tasting"]}', 'Culinary experiences and food lovers community', '#FFB347', '🍳', TRUE),
    (NULL, 'community', 'Arts & Creativity', '{"items": ["Painting","Photography","Writing","Music","DIY Crafts","Digital Art"]}', 'Creative expression and artistic collaboration', '#9B59B6', '🎨', TRUE),
    (NULL, 'community', 'Sports & Recreation', '{"items": ["Running","Cycling","Yoga","Team Sports","Hiking","Swimming"]}', 'Active lifestyle and recreational activities', '#3498DB', '⚽', TRUE),
    (NULL, 'community', 'Learning & Education', '{"items": ["Book Club","Language Learning","Online Courses","Workshops","Mentorship","Study Groups"]}', 'Community learning and skill development', '#2ECC71', '📚', TRUE),
    (NULL, 'community', 'Technology & Innovation', '{"items": ["Coding","AI & ML","Blockchain","Gadgets","Startups","Tech News"]}', 'Tech enthusiasts and innovation community', '#34495E', '💻', TRUE),
    (NULL, 'community', 'Parenting & Family', '{"items": ["New Parents","Toddler Activities","School Age","Teenagers","Family Events","Parenting Tips"]}', 'Family life and parenting support community', '#E84342', '👨‍👩‍👧', TRUE),
    (NULL, 'community', 'Sustainability & Environment', '{"items": ["Zero Waste","Gardening","Recycling","Green Energy","Conservation","Eco Products"]}', 'Eco-conscious living and environmental action', '#27AE60', '🌱', TRUE),

    -- 🏘️ LOCAL COMMUNITY CATEGORIES (4)
    (NULL, 'community', 'Local Events', '{"items": ["Concerts","Festivals","Markets","Meetups","Workshops","Networking"]}', 'Local community events and gatherings', '#F39C12', '📅', TRUE),
    (NULL, 'community', 'Neighborhood Watch', '{"items": ["Safety Alerts","Lost & Found","Community Patrol","Emergency Prep","Crime Prevention","Security Tips"]}', 'Community safety and neighborhood support', '#C0392B', '🚓', TRUE),
    (NULL, 'community', 'Volunteering', '{"items": ["Charity Work","Mentoring","Fundraising","Animal Rescue","Elder Care","Community Cleanup"]}', 'Giving back to the community through volunteering', '#16A085', '🤝', TRUE),
    (NULL, 'community', 'Local Business', '{"items": ["Shop Local","Small Business","Services","Recommendations","Reviews","Deals"]}', 'Supporting and discovering local businesses', '#2980B9', '🏪', TRUE),

    -- 💬 SOCIAL COMMUNITY CATEGORIES (4)
    (NULL, 'community', 'Hobbies & Interests', '{"items": ["Gaming","Gardening","Pets","Collecting","Board Games","Photography"]}', 'Connect with people who share your hobbies', '#8E44AD', '🎮', TRUE),
    (NULL, 'community', 'Support Groups', '{"items": ["Mental Health","Grief Support","Addiction Recovery","Chronic Illness","Caregivers","Anxiety Support"]}', 'Peer support and safe space communities', '#E67E22', '💚', TRUE),
    (NULL, 'community', 'Dating & Relationships', '{"items": ["Dating Tips","Relationship Advice","Friendship","Marriage","Breakups","Dating Safety"]}', 'Navigating relationships and dating community', '#E91E63', '💑', TRUE),
    (NULL, 'community', 'Spirituality & Faith', '{"items": ["Meditation","Prayer Groups","Religious Studies","Mindfulness","Retreats","Spiritual Growth"]}', 'Spiritual and faith-based community connections', '#9B59B6', '🕊️', TRUE)
) AS v(user_id, category_for, category_type, sub_types, description, color, icon, is_global)
WHERE NOT EXISTS (
    SELECT 1
    FROM public.categories c
    WHERE c.is_global = TRUE
      AND c.category_for = v.category_for
      AND lower(c.category_type) = lower(v.category_type)
);

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Global Categories Data Ready (Idempotent)';
END $$;
