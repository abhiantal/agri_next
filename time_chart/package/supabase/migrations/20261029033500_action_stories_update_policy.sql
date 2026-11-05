-- Add missing UPDATE policy on action_stories
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies 
        WHERE tablename = 'action_stories' AND policyname = 'action_stories_update_own'
    ) THEN
        CREATE POLICY "action_stories_update_own"
            ON public.action_stories
            FOR UPDATE
            USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;
END $$;
