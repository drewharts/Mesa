-- ============================================================================
-- Migration: list_saves (save someone else's public list to your profile)
-- NOT APPLIED. Needs Drew's approval before it runs on posfruqvibklcyfxmdbq.
-- ============================================================================
-- One row per (user, list) the user saved. The saved list is a bookmark to the
-- live original, never a copy. Saving grants no extra read access: the list's
-- own place_lists RLS (public / owner / collaborator) still decides what the
-- saver can see, so a list that goes private disappears from their profile.
--
-- Matches production as of 2026-11-30 (read-only check):
--   * users.id and place_lists.id are TEXT (ids stored in mixed case).
--   * identity is public.app_uid() (users.id of the caller), as in the
--     place_lists policies.
--   * paid lists are not live yet (no place_lists.price_tier, no list_purchases).
--     mesa_has_purchased_list() returns false until list_purchases exists.
--
-- RLS:
--   select / delete: only your own rows.
--   insert: only as yourself, only a list you can see that is public (or that
--           you bought), and never your own list.
--   update: no policy (rows are immutable; unsave = delete).
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.list_saves (
    user_id    TEXT        NOT NULL DEFAULT public.app_uid()
                           REFERENCES public.users(id) ON DELETE CASCADE,
    list_id    TEXT        NOT NULL
                           REFERENCES public.place_lists(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, list_id)
);

COMMENT ON TABLE public.list_saves IS
    'Lists a user saved from other people (bookmark to the live list). RLS: own rows only.';

-- The primary key (user_id, list_id) already serves "my saved lists" lookups by user_id.
-- list_id index: FK cascade when a list is deleted, and future "N saves" counts.
CREATE INDEX IF NOT EXISTS list_saves_list_id_idx ON public.list_saves (list_id);

-- True when the caller bought the list. Paid lists are not live yet, so this is
-- false until a list_purchases table exists. SECURITY DEFINER only so it can read
-- list_purchases regardless of that table's RLS; it only ever answers for app_uid().
CREATE OR REPLACE FUNCTION public.mesa_has_purchased_list(p_list_id TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_me  TEXT := public.app_uid();
    v_hit BOOLEAN := false;
BEGIN
    IF v_me IS NULL OR to_regclass('public.list_purchases') IS NULL THEN
        RETURN false;
    END IF;
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.list_purchases
                            WHERE list_id::text = $1 AND user_id = $2)'
       INTO v_hit
      USING p_list_id, v_me;
    RETURN COALESCE(v_hit, false);
END $$;

REVOKE ALL ON FUNCTION public.mesa_has_purchased_list(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mesa_has_purchased_list(TEXT) TO authenticated;

ALTER TABLE public.list_saves ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS list_saves_select_own ON public.list_saves;
CREATE POLICY list_saves_select_own ON public.list_saves
    FOR SELECT TO authenticated
    USING (user_id = (SELECT public.app_uid()));

DROP POLICY IF EXISTS list_saves_insert_own_public ON public.list_saves;
CREATE POLICY list_saves_insert_own_public ON public.list_saves
    FOR INSERT TO authenticated
    WITH CHECK (
        user_id = (SELECT public.app_uid())
        AND EXISTS (
            -- Runs under the caller's place_lists RLS, so only lists they can see qualify.
            SELECT 1 FROM public.place_lists pl
            WHERE pl.id = list_saves.list_id
              AND pl.user_id IS DISTINCT FROM (SELECT public.app_uid())
              AND (pl.is_public IS TRUE OR public.mesa_has_purchased_list(pl.id))
        )
    );

DROP POLICY IF EXISTS list_saves_delete_own ON public.list_saves;
CREATE POLICY list_saves_delete_own ON public.list_saves
    FOR DELETE TO authenticated
    USING (user_id = (SELECT public.app_uid()));

-- Data API: signed-in users only; no anon access, no UPDATE.
REVOKE ALL ON public.list_saves FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.list_saves TO authenticated;
