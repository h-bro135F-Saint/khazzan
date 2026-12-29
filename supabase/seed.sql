-- LOCAL SAMPLE DATA ONLY. The zones are rough rectangles, not real boundaries.
insert into public.service_zones (id, city_id, name_ar, name_en, boundary, active) values
  (1, 1, 'الدمام (تجريبي)', 'Dammam (sample)', '((49.95,26.36),(50.22,26.36),(50.22,26.52),(49.95,26.52))', true),
  (2, 2, 'الخبر (تجريبي)', 'Khobar (sample)', '((50.165,26.15),(50.24,26.15),(50.24,26.36),(50.165,26.36))', true),
  (3, 3, 'الظهران (تجريبي)', 'Dhahran (sample)', '((50.02,26.22),(50.165,26.22),(50.165,26.36),(50.02,26.36))', true);

alter role khazzan_api login password 'local-only';
