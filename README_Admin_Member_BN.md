# মিল ম্যানেজার — Admin / Member সংস্করণ

## এখনকার লাইভ Supabase প্রজেক্ট
- Project name: `Mil Manager`
- Project ref: `mzrsljyppelrcnwkemex`
- Project URL: `https://mzrsljyppelrcnwkemex.supabase.co`
- Region: Mumbai (`ap-south-1`)
- Browser-এ ব্যবহৃত Publishable Key: `sb_publishable_dA3q94ctSFysoPzlESfEJA_ib5m6M31`

এই প্রজেক্টে Admin/Member schema, RLS, role-based RPC এবং account-creation Edge Function deploy করা আছে। মূল spreadsheet থেকে নভেম্বর ২০২৬, ডিসেম্বর ২০২৬ ও জানুয়ারি ২০২৭-এর ৩ মাসের ডেটা সরাসরি private database-এ import করা হয়েছে। ব্যক্তিগত meal data HTML/JavaScript-এর মধ্যে রাখা হয়নি।

## অ্যাপে কী আছে
- **Admin:** সব মাস ও সব সদস্যের daily meal, deposit, balance, transaction history দেখা ও সম্পাদনা; নতুন মাস/সদস্য তৈরি; JSON backup; PDF print; নতুন Member/Admin account তৈরি।
- **Member:** শুধু নিজের নামের meal, deposit, eating cost, balance এবং নিজের deposit history দেখা; কোনো হিসাব edit করতে পারে না।
- Member-এর data server-side RPC-তে filter হয়; শুধু UI থেকে অন্য সদস্যদের row লুকানো নয়।
- Admin-এর পরিবর্তন ক্লাউডে auto-save হয়। অন্য ডিভাইসে প্রায় ১৫ সেকেন্ডের মধ্যে নতুন হিসাব দেখা যায়।
- Light/Dark mode, charts, responsive layout, month selector ও backup/export আছে।

## প্রথমবার চালু করা
1. `index.html` Chrome-এ খুলুন, অথবা GitHub Pages-এ publish করুন।
2. Login পেজে **প্রথম Admin অ্যাকাউন্ট তৈরি** ফর্মে Admin-এর নাম, নিজের ইমেইল এবং কমপক্ষে ১০ অক্ষরের পাসওয়ার্ড দিন।
3. Supabase email confirmation চাইলে নিজের ইমেইলে আসা link খুলুন। তারপর অ্যাপে ফিরে ওই ইমেইল ও পাসওয়ার্ড দিয়ে লগইন করুন।
4. প্রথম Admin account তৈরি হলে bootstrap form স্বয়ংক্রিয়ভাবে বন্ধ হয়ে যাবে।
5. Admin Dashboard-এর **অ্যাকাউন্ট ব্যবস্থাপনা** অংশ থেকে Member account তৈরি করুন। Member name-টি spreadsheet-এ ব্যবহৃত নামের সঙ্গে হুবহু মিলতে হবে (যেমন `মিনহাজ`)। অন্য নাম দিলে সেটি বর্তমান নির্বাচিত মাসে নতুন member হিসেবে যুক্ত হবে।
6. Member-কে তার login email ও temporary password দিন। সে লগইন করে শুধু নিজের হিসাব দেখবে।

## নিরাপত্তা
- `meal_profiles` টেবিলে RLS চালু; Member নিজের profile ছাড়া অন্য profile দেখতে পারে না। Admin সব profile দেখতে পারে।
- Meal state `private` schema-তে; public table route দিয়ে সরাসরি পড়া/লেখা যায় না।
- Member-এর data `meal_auth_get_data()`-তে server-side filter হয়।
- Save RPC শুধু Admin role যাচাই করে full state update করে; Member save করতে পারে না।
- Account-creation Edge Function caller-এর Supabase Auth session ও `role=admin` যাচাই করে।
- HTML-এ শুধু Publishable Key আছে। Publishable Key public client-এ ব্যবহারযোগ্য; **Secret / service-role key কখনো HTML, GitHub বা chat-এ দেবেন না**।
- একই সময়ে একাধিক Admin edit করলে শেষ save আগের snapshot প্রতিস্থাপন করতে পারে; একাধিক Admin একসঙ্গে edit না করাই ভালো। নিয়মিত JSON backup রাখুন।
- Shared computer হলে কাজ শেষে Log out করুন।

## GitHub Pages-এ প্রকাশ
1. ZIP extract করে `index.html` repository-এর root-এ রাখুন।
2. GitHub repository → **Settings → Pages** খুলুন।
3. **Deploy from a branch** নির্বাচন করে `main` branch ও `/ (root)` দিন।
4. Publish হওয়ার পর Supabase Dashboard → **Authentication → URL Configuration**-এ GitHub Pages URL-টি Site URL এবং Redirect URL হিসেবে যোগ করুন।
5. Email confirmation link ফেরত আসার URL হিসেবে প্রকাশিত app URL ব্যবহার হবে।

## Supabase schema SQL
- `admin_member_schema.sql` একটি fresh Supabase project-এ schema/RLS/RPC তৈরি করার জন্য consolidated SQL।
- এই package-এর সঙ্গে ব্যবহৃত live project-এ schema ইতিমধ্যে deploy করা; আবার চালানোর প্রয়োজন নেই।
- এই live project-এ spreadsheet data ইতিমধ্যে import করা হয়েছে; HTML-এ seed data রাখা হয়নি।

## Package files
- `index.html` — app
- `admin_member_schema.sql` — schema/RLS/RPC
- `supabase/functions/meal-admin-create-user/index.ts` — Admin-only account creation Edge Function source
- `README_Admin_Member_BN.md` — এই নির্দেশিকা

এই package-এ কোনো Secret Key বা service-role key নেই।
