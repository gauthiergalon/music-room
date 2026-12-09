-- The music provider changed from Tidal to Jamendo. Track ids are the
-- provider's: the old ones are unplayable now, and could even match an
-- unrelated Jamendo track. Queues, current tracks and the metadata cache are
-- emptied; rooms, users and everything else stay.
DELETE FROM queue;
UPDATE rooms
SET current_track = NULL, current_item = NULL, is_playing = false,
    current_position = 0, played_at = NULL;
DELETE FROM tracks;
