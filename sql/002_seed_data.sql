INSERT INTO hotel_bookings (id, org_id, hotel_id, city, checkin_date, checkout_date,
  amount, status, created_at)
  SELECT
    gen_random_uuid(),
    (ARRAY[
      '11111111-1111-1111-1111-111111111111',
      '22222222-2222-2222-2222-222222222222',
      '33333333-3333-3333-3333-333333333333',
      '44444444-4444-4444-4444-444444444444',
      '55555555-5555-5555-5555-555555555555'
    ]::uuid[])[floor(random() * 5 + 1)::int],
    'hotel_' || (floor(random() * 20) + 1)::text,
    (ARRAY['delhi', 'mumbai', 'bangalore', 'chennai', 'kolkata'])[floor(random() * 5 +
  1)::int],
    r.checkin,
    r.checkin + (floor(random() * 5) + 1)::int,
    round((random() * 900 + 100)::numeric, 2),
    (ARRAY['confirmed', 'cancelled', 'pending', 'completed'])[floor(random() * 4 + 1)::int],
    r.event_time
  FROM generate_series(1, 100000) AS s(i)
  CROSS JOIN LATERAL (
    SELECT
      (CURRENT_DATE - (floor(random() * 60))::int) AS checkin,
      NOW() - (random() * INTERVAL '90 days') AS event_time
    WHERE s.i IS NOT NULL
  ) AS r;

INSERT INTO booking_events (booking_id, event_type, payload, created_at)
  SELECT
    id,
    (ARRAY['booking_created', 'payment_received', 'booking_cancelled', 'checked_in',
  'checked_out'])[floor(random() * 5 + 1)::int],
    jsonb_build_object('source', 'seed_script', 'booking_status', status),
    created_at + (random() * INTERVAL '2 days')
  FROM hotel_bookings
  WHERE random() < 0.4;