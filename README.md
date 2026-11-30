# الفيروز — موقع المعرض

واجهة React/Vite عربية باتجاه RTL، مع كتالوج ديناميكي، حجز دون حساب، ولوحة إدارة محمية. الكتالوج لا يستخدم بيانات منتجات ثابتة في الواجهة. تزرع Migration أسماء المنتجات السبعة المطلوبة كمسودات، مخزونها صفر وأسعارها وصورها فارغة؛ لا تظهر للزوار حتى يراجعها الأدمن ويضيف بيانات المعرض الحقيقية.

## التشغيل المحلي

1. ثبّت Node.js 20 أو أحدث.
2. نفّذ `npm ci` ثم `npm run dev`.
3. انسخ `.env.example` إلى `.env` وأدخل عنوان Supabase ومفتاح النشر (publishable/anon). لا تضع Service Role Key في متغير يبدأ بـ `VITE_`.
4. نفّذ `supabase/migrations/202611270001_initial_schema.sql` من Supabase SQL Editor أو عبر Supabase CLI.

عند غياب إعداد Supabase تبقى الصفحة الرئيسية قابلة للعرض وتوضح أن المنتجات ستظهر بعد ربط قاعدة البيانات، ولا تعرض أسعارًا أو مخزونًا تخمينيًا.

## إعداد Supabase والأدمن

1. أنشئ مشروع Supabase، ثم نفّذ الـ migration.
2. في Google Cloud أنشئ OAuth Client من النوع **Web application**. أضف أصل الموقع (مثل `http://localhost:5173` للتطوير) إلى Authorized JavaScript origins، وأضف رابط callback الظاهر في إعداد Google Provider بمشروع Supabase إلى Authorized redirect URIs. ألصق Client ID وClient Secret في إعدادات Google Provider داخل Supabase؛ لا تضع الـ Secret في متغير `VITE_` أو في مستودع المشروع. راجع [دليل Supabase الرسمي لتسجيل الدخول باستخدام Google](https://supabase.com/docs/guides/auth/social-sign-in/auth-google) لمعرفة رابط callback الخاص بمشروعك.
3. في Supabase > Authentication > URL Configuration اجعل Site URL رابط الموقع المنشور، وأضف `http://localhost:5173/**` ورابط Vercel إلى Redirect URLs. يحتوي `supabase/config.toml` على Google provider للتطوير المحلي؛ انسخ `supabase/.env.example` إلى `supabase/.env` وضع فيه Client ID وClient Secret، ثم شغّل `supabase start`.
4. سجّل دخول الأدمن المقصود مرة واحدة بزر Google، ثم خذ `id` الخاص بحسابه من Authentication → Users. أضف صفًا واحدًا فقط في `public.admin_users` من SQL Editor: `insert into public.admin_users(user_id) values ('UUID-OF-THE-ADMIN');`. لا تمنح أي مستخدم آخر صفًا في هذا الجدول. لا يستطيع العميل تعديل جدول الصلاحيات. بعد إنشاء حساب الأدمن، يمكن تعطيل تسجيل المستخدمين الجدد من إعدادات Authentication؛ لا تعطل التسجيل قبل إنشاء حساب الأدمن.
5. أدخل بيانات التواصل الحقيقية في `public.site_settings` (المفاتيح: `phone`, `whatsapp` بصيغة دولية دون +، `address`, `instagram`, `maps_url`, `about`). اتركها فارغة إلى حين توفرها. حد المخزون المنخفض `low_stock_threshold` افتراضيًا 5 ويمكن تغييره من لوحة الإدارة.
6. الإدارة متاحة على `/admin`; Google OAuth وحده لا يمنح الصلاحية. تحقق قاعدة البيانات من جدول الأدمن عبر `is_admin()` وسياسات RLS. يفرض `is_admin_assured()` مستوى AAL2 على عمليات الإدارة بعد تفعيل MFA.
7. بعد إنشاء صف الأدمن، افتح تبويب «الأمان» داخل لوحة الإدارة وفعّل TOTP من تطبيق مصادقة. يتطلب ذلك مسح QR وإدخال الرمز مرة واحدة؛ بعدها يفرض Supabase تحدي TOTP عند تسجيل الدخول، وتتحقق RLS من AAL2 قبل عمليات الإدارة. لا تعتبر MFA مفعّلًا قبل إكمال هذه الخطوات.

الحجوزات تنفذ في دالة PostgreSQL واحدة بقفل صف المنتج، وتخصم المخزون ضمن المعاملة نفسها. الإلغاء عبر `update_reservation_status` يعيد المخزون مرة واحدة فقط، والانتقال من حالة نهائية مرفوض. صور المنتجات في bucket عام للقراءة، والرفع والحذف محصوران بالأدمن. المفتاح السري غير موجود في الواجهة.

## النشر

- استورد المجلد إلى Vercel؛ يتضمن `vercel.json` أمر البناء ومجلد `dist` وإعادة كتابة مسارات React Router.
- أضف إلى إعدادات Vercel `VITE_SUPABASE_URL` و`VITE_SUPABASE_PUBLISHABLE_KEY` و`VITE_SITE_URL` (عنوان Vercel الأساسي أو النطاق الفعلي)، ثم نفّذ `npm run build` للنشر. يولّد البناء `sitemap.xml` و`robots.txt` باستخدام `VITE_SITE_URL`.
- اضبط Site URL وRedirect URLs في Supabase على عنوان Vercel. عند إضافة نطاق خاص أضفه هناك أيضًا؛ لا يوجد نطاق ثابت داخل الشيفرة.
- استضف التطبيق كـ SPA مع fallback إلى `/index.html` لمسارات React Router.

## ما يحتاج إعدادًا قبل الإطلاق

- المشروع لم يُربط بمثيل Supabase حقيقي ولم يُنشر بعد؛ يلزم إكمال OAuth، منح حساب الأدمن الوحيد، وإدخال بيانات المعرض والصور والأسعار والمخزون الحقيقية.
- واجهة إعداد TOTP وسياسات AAL2 موجودة، لكنها غير مفعّلة للحساب حتى يسجل الأدمن دخوله ويمسح QR ويتحقق من الرمز.
- الكتالوج يدعم البحث بالكلمات المفتاحية و«عرض المزيد»، وصفحة الحجوزات تستخدم بحثًا وفلترة وترقيم صفحات من قاعدة البيانات. إدارة التصنيفات والمنتجات والصور، إعدادات التواصل، تفاصيل الحجوزات، TOTP/AAL2، canonical وsitemap ضمن البناء موجودة.
- نجح بناء Vite محليًا. لم يُختبر تسجيل Google أو حجز متزامن أو استرجاع المخزون أو دورة TOTP على قاعدة Supabase حية؛ نفّذ اختبارات القبول في مشروع الإطلاق قبل الإعلان عن جاهزية الإنتاج.
