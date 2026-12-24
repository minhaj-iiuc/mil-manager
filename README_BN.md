# Mil Manager React (Vite + Supabase)

এটি React + Vite ভিত্তিক নতুন UI সংস্করণ। Supabase Auth login/signup যুক্ত আছে। বর্তমান Supabase schema-তে `meal_profiles` আছে; meal/month/expense tables নেই, তাই সেগুলোর UI-তে এখনো live হিসাব দেখায় না।

## 1) Local setup
1. Node.js LTS ইনস্টল করো।
2. এই ফোল্ডারে Terminal/PowerShell খোলো।
3. `npm install`
4. `.env.example` কপি করে `.env` বানাও।
5. `.env`-এ Supabase URL ও Publishable Key বসাও।
6. `npm run dev`

## 2) Build
`npm run build`

## 3) GitHub Pages
- `vite.config.js`-এ base `/mil-manager/` রাখা হয়েছে।
- `dist/` build output deploy করতে হবে; source files সরাসরি GitHub Pages-এ দিলে React app build হবে না।
- GitHub Actions workflow পরের ধাপে যোগ করা যাবে বা Actions-এ Vite build workflow সেট করতে হবে।

## Security
- শুধু `sb_publishable_...` key ব্যবহার করবে।
- `service_role` / Secret key কখনো frontend বা GitHub-এ দেবে না।
- Admin role client-side থেকে নিজেরা বেছে নিতে পারবে না; Supabase-এর trusted admin process দিয়ে role assign করতে হবে।
