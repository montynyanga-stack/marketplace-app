-- Savanna: WIPE ALL CONTENT. THIS CANNOT BE UNDONE.
-- Deletes every listing, photo record, like, comment, share, message,
-- conversation, favourite, review, report, block and notification, for ALL users.
-- Keeps: accounts, profiles, locations, categories.
-- After running, also empty the photo storage (see the bottom).

do $$
declare t text;
begin
  foreach t in array array[
    'notifications','comment_likes','messages','conversations','listing_comments',
    'listing_likes','listing_shares','favourites','reviews','reports','blocks',
    'listing_images','listings'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('truncate table public.%I restart identity cascade', t);
    end if;
  end loop;
end $$;

-- Photos and chat files live in Storage and SQL cannot delete them.
-- Supabase > Storage > open "listing-images" > select all > Delete. Do the same for "chat-media".
