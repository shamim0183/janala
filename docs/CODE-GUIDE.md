# কোডের গাইড: কোন ফাইলে কী, কোথায় কী বদলাবেন

নিজে কোড বুঝতে ও ছোট জিনিস বদলাতে এটা পড়ুন। প্রতিটা বড় ফাইলের শুরুতেও লেখা আছে ফাইলটা কী করে।

## ১. দুইটা অ্যাপ, দুইটা branch

| অ্যাপ | Branch | কোড | ভাষা |
|---|---|---|---|
| Normal Janala (Android, TV, PC, Samsung, LG, ওয়েব) | `main` | `apps/web/src`, `packages/core/src` | TypeScript / React |
| Janala Next | `flutter` | `apps/flutter/lib` | Dart / Flutter |

একই জিনিস দুই অ্যাপেই থাকে। এক জায়গায় বদলালে অন্যটাতেও বদলান।

## ২. ফোল্ডার (Normal)

| ফোল্ডার | কী আছে |
|---|---|
| `apps/web/src/features/catalog` | হোম, মুভি, সিরিজ, সার্চ, সার্ভার, টাইটেল পেজ |
| `apps/web/src/features/live_tv` | লাইভ টিভি পেজ, ক্যাটাগরি, TV-র পাশের তালিকা |
| `apps/web/src/features/playback` | ভিডিও প্লেয়ার (ওয়েব আর PC) |
| `apps/web/src/features/downloads`, `local`, `settings`, `sync` | ডাউনলোড, নিজের ভিডিও, সেটিংস, ডিভাইস সিঙ্ক আর সাপোর্ট পপআপ |
| `apps/web/src/components` | মেনু, বাটন, "কী নতুন" কার্ড |
| `apps/web/src/lib` | পর্দার পেছনের কাজ: সার্ভার খোঁজা, চ্যানেল চেক, সেটিংস, লেখা |
| `apps/web/android/app/src/main/java/net/janala/app` | Android-এর নিজস্ব অংশ: প্লেয়ার, ডাউনলোড |
| `packages/core/src` | সব ডিভাইসের একই নিয়ম: ফাইলের নাম পড়া, সার্চ, সার্ভারের ধরন চেনা |
| `apps/hub/src` | PC অ্যাপ (Hub) |
| `site/static` | ওয়েবসাইট |

Next-এ `apps/flutter/lib/features/<একই নাম>`, `lib/ui` (চেহারা), `lib/engine` (পেছনের কাজ), `lib/core` (নিয়ম)।

## ৩. "এটা বদলাতে চাই"

Normal-এর পথ `apps/web/src/` থেকে, Next-এর পথ `apps/flutter/lib/` থেকে।

| কী বদলাবেন | Normal | Next |
|---|---|---|
| অ্যাপের কোনো লেখা | `lib/i18n.ts` (`bn` বাংলা, `en` English); না পেলে লেখাটা দিয়ে খুঁজুন | লেখাটা দিয়ে খুঁজুন: `t('English', 'বাংলা')` |
| "কী নতুন" তালিকা | `components/WhatsNew.tsx`: `POINTS`, সাথে `NEWS_ID` | `ui/whats_new.dart`: `_points`, সাথে `kNewsId` |
| মূল লাল রং | `apps/web/tailwind.config.js`: `brand` | `ui/app.dart`: `brand` |
| মেনুর আইটেম | `components/Nav.tsx`: `ITEMS` | `main.dart` |
| হোমের সারি (বাংলা, হিন্দি…) | `packages/core/src/catalog.ts`: `ROWS` | `core/catalog.dart` |
| মুভি পেজের ক্যাটাগরি বাটন | `features/catalog/presentation/BrowsePage.tsx`: `CATS` | `features/catalog/presentation/screens/browse_screen.dart` |
| সার্চের নিচের শব্দগুলো | `features/catalog/presentation/SearchPage.tsx`: `QUICK_QUERIES` | `browse_screen.dart` |
| লাইভ টিভির ট্যাব | `features/live_tv/domain/liveCats.ts`: `LIVE_CATS` | `features/live_tv/domain/live_cats.dart` |
| কোনো চ্যানেল বাংলাদেশ ট্যাবে আনা | একই ফাইলে `BD_NAMES` | একই ফাইলে `_bdNames` |
| আটকে গেলে কত সেকেন্ডে অন্য সার্ভার | `packages/core/src/stall.ts`: `STALL` | `engine/live_switch.dart` |
| স্লিপ টাইমারের মিনিট (৩০, ৬০, ৯০) | `lib/sleepTimer.ts`: `SLEEP_CHOICES`, আর Android-এ `SleepTimer.java`: `CHOICES` | `engine/sleep_timer.dart`: `choices` |
| নতুন পর্ব কতক্ষণ পরপর খোঁজে, কতদিন হোমে থাকে | `lib/newEpisodes.ts`: `LOOK_EVERY`, `KEEP` | `engine/new_episodes.dart`: `_every`, `_keep` |
| লাইভ অনলাইন ও এখন কী চলছে পিং | `lib/livePresence.ts`: `DEFAULT_NEXT_SEC` | `engine/live_presence.dart`: `_defaultNextSec` |
| নতুন ইউজারের শুরুর সেটিংস | `lib/settings.ts`: `DEFAULTS` | `engine/engine.dart` ও `ui/app.dart` |
| ওয়েবসাইটের লেখা | `site/static/index.html`: বাংলা HTML-এ, English `EN_MAP` তালিকায় (`/en` page এ থেকেই তৈরি হয়) | |
| ওয়েবসাইটের install গাইড (বাংলা + English) | `scripts/site-guides.mjs` | লেখা বদলালে `UPDATED` তারিখও বদলান। Samsung-এর বাংলা গাইড `site/static/tv.html` |

## ৪. নিরাপদে নিজে বদলানো

1. GitHub-এ ফাইলটা খুলুন (উপরে ঠিক branch বাছুন), ✏️ চাপুন, বদলান।
2. নিচে **Create a new branch** বাছুন, নাম দিন `ai/<কাজ>`, তারপর **Propose changes**। সরাসরি `main` বা `flutter`-এ save করবেন না, কয়েক মিনিটে সবার কাছে চলে যায়।
3. Pull request-এ সবুজ ✓ এলে merge করুন। লাল হলে merge করবেন না।
4. ভুল হলে: merge করা pull request-এ **Revert** চাপুন।

**সহজ, নিজে বদলানো যায়:** উদ্ধৃতি চিহ্নের ভেতরের লেখা, রঙের কোড, তালিকার নাম। চিহ্ন (`'` `,` `[` `]`) যেমন আছে তেমন রাখুন।

**আগে জিজ্ঞেস করুন:** প্লেয়ার (`JanalaVlcActivity.java`, `player_screen.dart`), সিঙ্ক, সেটিংসে যে নামে জিনিস জমা হয় (`janala:…`), আপডেটের ঠিকানা। ছোট ভুলেও ইউজারের জমা জিনিস হারাতে পারে।

## ৫. Comment পড়ার নিয়ম

- ফাইলের শুরুর comment: ফাইলটা কী করে, কোথায় কী বদলাবেন।
- কাজের (function) ওপরের comment: কেন এভাবে করা, কোন সমস্যার জন্য (`#173` মানে ওই নম্বরের issue)।
- `//` দিয়ে শুরু লাইন অ্যাপ চালায় না, শুধু মানুষের জন্য।
