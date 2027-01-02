/// "What's new" (once per update, in Bangla / English) and "a new version is out" — the same
/// system as the current Janala app: what changed, then the Telegram group to report problems.
/// (PC: the same notice, it opens the Windows ZIP)
/// To show a new list after the next update: change [kNewsId] and [_points] (newest first).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../engine/engine.dart';
import '../engine/win_update.dart';
import 'app.dart';
import '../features/settings/presentation/screens/settings_screen.dart' show telegram;
import '../features/sync/presentation/widgets/sync_widgets.dart';

const kNewsId = 'next-0.5.98';

/// shown in Settings (keep in step with pubspec.yaml)
const kVersion = '0.5.102';

/// this build's number (CI passes the GitHub run number with --dart-define=BUILD=…)
const kBuild = int.fromEnvironment('BUILD');

/// written by CI next to the APKs on the next-beta release: {"build": 42, "version": "0.3.0"}
const _latestUrl = 'https://github.com/shamim0183/janala/releases/download/next-beta/next.json';

List<(String, String)> get _points => const [
      ('Faster startup on Android TV, smoother Live TV <-> player switching, and a helpful notice for users outside Bangladesh explaining how to play local files (My Videos) or add custom servers', 'Android TV-তে অ্যাপ এখন আরও দ্রুত চালু হবে, লাইভ টিভি ও প্লেয়ার সুইচ আরও স্মুথ হয়েছে, এবং বাংলাদেশের বাইরে থেকে সংযুক্ত হলে নিজের ফাইল (আমার ভিডিও) বা নিজস্ব সার্ভার ব্যবহারের নির্দেশনা দেখাবে'),
      ('Search always shows latest releases first, plus player brightness & sorting (#220): remembers brightness per movie/series, Settings option for 100% default brightness, clickable actor/director names, and sorting Movies & Series by IMDb rating, popularity or release year', 'সার্চে এখন সবসময় নতুন মুভি/সিরিজ আগে দেখাবে, সাথে প্লেয়ারের ব্রাইটনেস ও সর্টিং (#220): প্রতিটা মুভি/সিরিজের ব্রাইটনেস মনে রাখা, Settings-এ ১০০% ডিফল্ট ব্রাইটনেস, অভিনেতা/পরিচালকের নামে ক্লিক করলে ওনার সব মুভি, আর IMDb রেটিং/জনপ্রিয়/সাল অনুযায়ী সাজানো'),
      ('Budget Android TVs (32-bit / low-RAM, e.g. Pentanik): uses the safer OpenGL renderer, cuts RAM and background scan load, and turns off background menu music by default so the TV no longer freezes', 'বাজেট Android TV (কম RAM / 32-bit, যেমন Pentanik): নিরাপদ OpenGL রেন্ডারার, কম RAM ও হালকা সার্ভার স্ক্যান, আর ব্যাকগ্রাউন্ড মিউজিক ডিফল্ট অফ করা হয়েছে যাতে টিভি আর হ্যাং বা ফ্রিজ না হয়'),
      ('Live online count: while Anonymous statistics are on, the app sends a tiny 3-minute heartbeat (general section only, never film or channel names) kept in memory for 5 minutes. Switch it off any time in Settings → Anonymous statistics', 'অনলাইন ডিভাইস গণনা: নাম-পরিচয়হীন পরিসংখ্যান চালু থাকলে অ্যাপ খোলা থাকা অবস্থায় প্রতি ৩ মিনিটে ছোট একটি সিগন্যাল (শুধু সাধারণ অংশ, কখনোই মুভি বা চ্যানেলের নাম নয়) ৫ মিনিটের জন্য মেমোরিতে থাকে। Settings → নাম-পরিচয়হীন পরিসংখ্যান থেকে যেকোনো সময় বন্ধ করতে পারবেন'),
      ('Sleep timer: the moon button in the player stops films and live TV by itself after 30, 60 or 90 minutes. A minute before the end you can press “Keep playing”', 'স্লিপ টাইমার: প্লেয়ারের চাঁদ বোতামে চাপলে ৩০, ৬০ বা ৯০ মিনিট পর মুভি বা লাইভ টিভি নিজে বন্ধ হয়। বন্ধ হওয়ার এক মিনিট আগে “চালু রাখুন” চাপলে চলতে থাকে'),
      ('New episodes: when a series in your ♥ Favourites gets a new episode, Home shows it in its own row', 'নতুন পর্ব: ♥ পছন্দের সিরিজে নতুন পর্ব এলে হোমে আলাদা সারিতে দেখা যায়'),
      ('Android: a phone, WhatsApp or Messenger call pauses the video, and it goes on after the call', 'Android: ফোন, WhatsApp বা Messenger-এ কল এলে ভিডিও থেমে যায়, কল শেষে নিজে থেকেই আবার চলে'),
      ('Adding your own M3U: a list that shows “Working” is now really added, and its channels show in Live TV at once. An ordinary website no longer shows “Working”', 'নিজের M3U যোগ: “চালু আছে” দেখালে লিস্ট এখন সত্যিই যোগ হয়, আর চ্যানেল সাথে সাথে লাইভ টিভিতে আসে। সাধারণ ওয়েবসাইটে আর “চালু আছে” দেখায় না'),
      ('Live TV: the ✕, sound and full-screen buttons of the small player hide after 5 seconds; tap the picture to see them again', 'লাইভ টিভি: ছোট প্লেয়ারের ✕, শব্দ আর ফুল স্ক্রিন বোতাম ৫ সেকেন্ড পর লুকিয়ে যায়, ছবিতে একবার চাপলে আবার আসে'),
      ('The box for writing feedback is much bigger, so a long message is easy to write, read and edit', 'মতামত লেখার বক্স অনেক বড় হয়েছে, লম্বা লেখাও সহজে লেখা, পড়া আর ঠিক করা যায়'),
      ('Live TV on Android TV: just ↑ ↓ on the remote changes the channel, no menu needed. The channels of your category show at the side: hold ↑ ↓ to run to one far away, ← → changes the category, OK plays at once', 'Android টিভিতে লাইভ টিভি: রিমোটের ↑ ↓ চাপলেই চ্যানেল বদলায়, মেনু খুলতে হয় না। পাশে আপনার ক্যাটাগরির চ্যানেলগুলো দেখায়: দূরের চ্যানেলে যেতে ↑ ↓ চেপে ধরুন, ← → চাপলে ক্যাটাগরি বদলায়, OK চাপলে সাথে সাথে চলে'),
      ('Phones: small buttons (♥ on Live TV channels, Football / Cricket, “See all”, Support) are bigger and easier to tap', 'ফোনে ছোট বোতামগুলো (লাইভ টিভি চ্যানেলের ♥, ফুটবল / ক্রিকেট, “সব দেখুন”, সাপোর্ট) এখন বড় আর সহজে চাপা যায়'),
      ('Continue watching: what you played last comes first, and a series stays there until its last episode. Open it and the big button goes on with the right episode', '“আবার দেখুন”: শেষ যেটা চালিয়েছেন সেটা সবার আগে, আর সিরিজের শেষ পর্ব পর্যন্ত সিরিজটা ওখানেই থাকে। খুললে বড় বোতামেই ঠিক পর্বটা চালু হয়'),
      ('Live TV: finding the channels that play on your internet is much faster', 'লাইভ টিভি: আপনার ইন্টারনেটে কোন চ্যানেল চলে তা খোঁজা এখন অনেক ফাস্ট'),
      ('Live TV in full screen: the Audio and Subtitles buttons show only when the channel has more than one audio or has subtitles. Compatibility mode (for a broken picture) is now in Settings too', 'লাইভ টিভি ফুল স্ক্রিন: চ্যানেলে একাধিক অডিও বা সাবটাইটেল থাকলে তবেই অডিও আর সাবটাইটেল বোতাম দেখা যায়। কম্প্যাটিবিলিটি মোড (ছবি ভাঙলে) এখন Settings-এও আছে'),
      ('Live TV categories sorted again: Bangladesh shows only Bangladeshi channels, Kolkata’s Bangla channels are in India Bangla, the English tab is back, and movies have three tabs: Bangla, Hindi and English', 'লাইভ টিভির ট্যাব আবার গোছানো: “বাংলাদেশ” ট্যাবে শুধু বাংলাদেশের চ্যানেল, কলকাতার চ্যানেল “ভারতীয় বাংলা”-তে, “ইংরেজি” ট্যাব ফিরেছে, আর মুভির তিনটা আলাদা ট্যাব: বাংলা, হিন্দি, ইংরেজি'),
      ('Anonymous statistics (if you have them on) now start on time and are not lost when the internet is off at the start. If you switched them off, they stay off', 'নাম-পরিচয়হীন পরিসংখ্যান (চালু থাকলে) এখন ঠিক সময়ে শুরু হয়, আর অ্যাপ খোলার সময় নেট না থাকলেও হারায় না। আপনি বন্ধ করে থাকলে বন্ধই আছে'),
      ('Home on the phone: the Support card is small and easy to read now', 'ফোনের হোমে সাপোর্ট কার্ড এখন ছোট আর পড়তে সহজ'),
      ('Live TV: your favourites and the Bangla channels are checked first, the check goes on slowly while you watch, and a channel that gave no picture is dimmed', 'লাইভ টিভি: পছন্দের আর বাংলা চ্যানেল আগে চেক হয়, দেখার সময়ও চেক ধীরে চলতে থাকে, আর যে চ্যানেলে ছবি আসেনি সেটা ঝাপসা দেখায়'),
      ('Live TV: a picture that stands still gets a fresh link, then other servers are tried, four at most, and a channel that is off says so instead of loading for ever', 'লাইভ টিভি: ছবি আটকে গেলে নতুন করে সংযোগ হয়, তারপর অন্য সার্ভার চেষ্টা হয় (সব মিলিয়ে সর্বোচ্চ ৪ বার)। চ্যানেল বন্ধ থাকলে আর ঘুরতে থাকে না, লেখা দেখায়'),
      ('Series: every episode has its own download button beside it', 'সিরিজ: এখন প্রতিটা এপিসোডের পাশেই আলাদা ডাউনলোড বাটন'),
      ('Locking the phone or opening another app no longer sends the video back to the start', 'ফোন লক করলে বা অন্য অ্যাপে গেলে ভিডিও আর শুরুতে ফিরে যায় না'),
      ('Live TV: a channel that doesn’t start moves to another server sooner, and the small player shows only the picture, without the channel name on it', 'লাইভ টিভি: কোনো চ্যানেল চালু না হলে আরও তাড়াতাড়ি অন্য সার্ভারে যায়, আর ছোট প্লেয়ারে ছবির উপর চ্যানেলের নাম থাকে না'),
      ('The “2×” note while you hold the picture is smaller and higher up', 'স্ক্রিন চেপে ধরলে যে “2×” লেখা আসে সেটা এখন ছোট আর আরও উপরে'),
      ('Live TV: when your internet drops for a while, good channels are no longer hidden. The ones hidden by mistake come back by themselves', 'লাইভ টিভি: নেট কিছুক্ষণ চলে গেলে ভালো চ্যানেল আর তালিকা থেকে হারায় না। আগে ভুলে লুকানো চ্যানেলগুলো নিজে থেকেই ফিরে আসবে'),
      ('♥ Favourite channels always stay in your list, also when one doesn’t answer for a while', '♥ পছন্দের চ্যানেল সবসময় তালিকায় থাকে, কোনোটা কিছুক্ষণ সাড়া না দিলেও'),
      ('Phone: want channels in full screen every time? Settings → Customize Home & Live TV → Always open channels in full screen', 'ফোনে: চ্যানেল সবসময় ফুল স্ক্রিনে চান? Settings → হোম ও লাইভ টিভি সাজান → চ্যানেল সবসময় ফুল স্ক্রিনে খোলো'),
      ('Problems report themselves: if the app crashes, stays black, or a video, button or search doesn’t work, Janala sends a small report so it can be fixed (what happened, device model, the last few steps; never film names, searches, links or passwords). Off switch: Settings → Automatic problem reports', 'সমস্যা হলে জানালা নিজেই জানাবে: অ্যাপ ক্র্যাশ, কালো স্ক্রিন, বা ভিডিও, বোতাম, সার্চ কাজ না করলে ছোট একটা রিপোর্ট যায়, যাতে ঠিক করা যায় (কী হয়েছে, ডিভাইস মডেল, শেষ কয়েকটা ধাপ; মুভির নাম, সার্চ, লিংক বা পাসওয়ার্ড কখনো না)। বন্ধ করা যায়: Settings → সমস্যা হলে নিজে নিজে জানানো'),
      ('Live TV in full screen: ⏮ ⏭ next to Play go to the previous / next channel of the list you are in (♥ Favourites stays Favourites), and turning the phone keeps that list open', 'লাইভ টিভি ফুল স্ক্রিনে: প্লে বোতামের পাশে ⏮ ⏭ চাপলে যে তালিকায় আছেন তার আগের / পরের চ্যানেল (♥ পছন্দের থেকে এলে সেটাই থাকে), ফোন ঘোরালেও তালিকা বদলায় না'),
      ('Live TV in full screen on the phone: smaller buttons and channel logos, so much more of the picture stays free; ♥ and search are one tap away', 'ফোনে লাইভ টিভি ফুল স্ক্রিন: বোতাম আর চ্যানেলের লোগো ছোট হয়েছে, তাই ছবি অনেক বেশি দেখা যায়; ♥ আর খোঁজা এক চাপেই'),
      ('Backup file (Settings, phone and PC): save your history, lists, ♥ channels and settings in one file and restore them on a new device, even when no linked device is left. Works between Janala and Janala Next', 'ফাইলে ব্যাকআপ (Settings, ফোন ও PC): হিস্ট্রি, তালিকা, ♥ চ্যানেল আর সেটিংস এক ফাইলে রাখুন, নতুন ডিভাইসে সেখান থেকে ফিরিয়ে আনুন, লিংক করা কোনো ডিভাইস না থাকলেও। Janala আর Janala Next দুটোতেই একই ফাইল চলে'),
      ('Live TV shows exactly how many channels play on your internet, counting up while the check runs (dimmed = not checked yet). Channels that answer fastest come first, and the page is smoother with thousands of channels', 'আপনার ইন্টারনেটে ঠিক কতটা চ্যানেল চলে লাইভ টিভি এখন সেটাই দেখায়, চেক চলার সাথে সংখ্যা বাড়ে (ঝাপসা = এখনো চেক হয়নি)। যেগুলো সবচেয়ে দ্রুত সাড়া দেয় সেগুলো আগে, আর হাজার হাজার চ্যানেলেও পাতাটা আরও মসৃণ'),
      ('Privacy: anonymous statistics (device model only) are now on by default, only ever used as totals to improve Janala and in summary reports that may be given or sold to partners such as ISPs; never your name, phone number or what you watch. If you said no before, it stays off. Switch it off any time: Settings → Anonymous statistics. Privacy policy: janalabd.cv/privacy.html', 'গোপনীয়তা: নাম-পরিচয়হীন পরিসংখ্যান (শুধু ডিভাইস মডেল) এখন থেকে শুরুতেই চালু থাকবে। শুধু মোট হিসাবে ব্যবহার হয়, জানালা উন্নত করতে আর সারাংশ রিপোর্টে, যা ISP-র মতো পার্টনারদের দেওয়া বা বিক্রি করা হতে পারে; নাম, ফোন নম্বর বা কী দেখেন তা কখনো পাঠানো হয় না। আগে “না” বলে থাকলে বন্ধই থাকবে। যেকোনো সময় বন্ধ করুন: সেটিংস → নাম-পরিচয়হীন পরিসংখ্যান। গোপনীয়তা নীতি: janalabd.cv/privacy.html'),
      ('Live TV, newly organised: Bangladesh, Bangla News and India Bangla each have their own category, then Sports, Kids, Movies and the rest. Every category shows how many channels it has, with Bangla channels and the best picture (4K, Full HD) first', 'লাইভ টিভি নতুন করে সাজানো: বাংলাদেশ, বাংলা খবর আর ভারতীয় বাংলা এখন আলাদা ক্যাটাগরি, তারপর খেলা, কিডস, মুভি আর বাকিগুলো। কোন ক্যাটাগরিতে কতটা চ্যানেল তা পাশেই লেখা, আর বাংলা চ্যানেল ও সবচেয়ে ভালো ছবি (4K, Full HD) আগে'),
      ('Live TV no longer stutters while Janala checks channels: the check waits while you watch. A channel that doesn’t open or keeps stopping moves to the same channel on another server by itself', 'চ্যানেল চেক চলার সময় লাইভ টিভি আর আটকাবে না: দেখার সময় চেক থেমে থাকে। কোনো চ্যানেল না খুললে বা বারবার আটকালে নিজে থেকেই একই চ্যানেলের অন্য সার্ভারে চলে যায়'),
      ('Opening the app: “No movie server answered” no longer flashes while your saved movies are opening or servers are still being checked', 'অ্যাপ খোলার সময়: সেভ করা মুভির তালিকা খোলা বা সার্ভার চেক চলার মধ্যে আর ভুল করে “কোনো মুভি সার্ভার পাওয়া যায়নি” দেখায় না'),
      ('Search by actor or director: type a name (e.g. Shah Rukh Khan, Christopher Nolan) to see their movies and series on your servers', 'অভিনেতা বা পরিচালকের নাম দিয়ে খোঁজা: নাম লিখলেই (যেমন Shah Rukh Khan, Christopher Nolan) আপনার সার্ভারে থাকা তাঁর মুভি-সিরিজ দেখাবে'),
      ('Default speed and “Hide CAM prints” in Settings; press and hold the picture for 2× speed, let go to return (holding the subtitles still moves them)', 'Settings-এ ডিফল্ট স্পিড আর “CAM print লুকান”; ভিডিও চলার সময় স্ক্রিন চেপে ধরলে 2× স্পিড, ছাড়লে আগের মতো (সাবটাইটেল চেপে ধরলে আগের মতোই সরানো যায়)'),
      ('Phone player: a Speed button, and every button stays on screen when the phone is upright (“Fit” no longer goes off the right edge)', 'ফোনের প্লেয়ার: Speed বোতাম যোগ হয়েছে, আর ফোন খাড়া রাখলেও সব বোতাম স্ক্রিনে থাকে (“Fit” আর ডানে হারিয়ে যায় না)'),
      ('Linked devices (Settings → Link Devices): watched marks, Live TV ♥ channels, languages and favourite servers will also stay the same on all your devices; a new device copies your Home layout and subtitle look once. Starts by itself in early January. Servers you added yourself are never sent', 'লিংক করা ডিভাইস (Settings → ডিভাইস লিংক): দেখা হয়েছে চিহ্ন, লাইভ টিভির ♥ চ্যানেল, ভাষা আর প্রিয় সার্ভারও আপনার সব ডিভাইসে এক থাকবে; নতুন ডিভাইসে হোমের সাজ আর সাবটাইটেলের চেহারা একবার কপি হবে। জানুয়ারির শুরুতে নিজে থেকেই চালু হবে। নিজে যোগ করা সার্ভার কখনো পাঠানো হয় না'),
      ('Watched: marking an episode by press and hold now stays; before, sync took the mark away a moment later', 'দেখা হয়েছে: পর্ব চেপে ধরে দেওয়া চিহ্ন এখন থাকে; আগে sync চালু থাকলে একটু পরেই উঠে যেত'),
      ('Live TV: Full HD and HD channels come first in every category, and the best-picture copy of a channel plays first', 'লাইভ টিভি: প্রতিটা ক্যাটাগরিতে Full HD আর HD চ্যানেল আগে দেখায়, আর একই চ্যানেলের সবচেয়ে ভালো কোয়ালিটির কপি আগে চলে'),
      ('Live TV: the Bangla category no longer shows foreign channels with similar names (e.g. Dutch “RTV …”)', 'লাইভ টিভি: বাংলা ক্যাটাগরিতে আর একই রকম নামের বিদেশি চ্যানেল (যেমন ডাচ “RTV …”) দেখায় না'),
      ('Settings is shorter: favourite servers are now starred only on a title page (☆), and a language in your order can’t be blocked at the same time', 'সেটিংস ছোট হলো: প্রিয় সার্ভার এখন শুধু মুভির পাতায় ☆ দিয়ে, আর ক্রমে রাখা ভাষা একসাথে ব্লক করা যায় না'),
      ('Favourite servers on the title page: tap ☆ next to a server to make it a favourite (or take it off) — its files come first everywhere', 'মুভির পাতায় প্রিয় সার্ভার: সার্ভারের পাশে ☆ চাপলে প্রিয় হয় (আবার চাপলে উঠে যায়) — সব জায়গায় এর ফাইল আগে আসে'),
      ('Adding a server: a server that works is no longer refused as unreachable; a website with no server Janala can read now says so', 'সার্ভার যোগ: চলা সার্ভারকে আর “খোলে না” বলে ফেরানো হয় না; যে সাইটে জানালা পড়তে পারে এমন সার্ভার নেই, সেটা এখন পরিষ্কার বলে দেয়'),
      ('Subtitles: broken letters like “â™ª” or “donâ€™t” are fixed by themselves (♪, don’t); pick the subtitle colour next to its size in Audio & subtitles. Speed 1.75× added', 'সাবটাইটেল: “â™ª” বা “donâ€™t”-এর মতো ভাঙা অক্ষর নিজে থেকেই ঠিক হয়ে যায় (♪, don’t); অডিও ও সাবটাইটেল মেনুতে মাপের পাশে রংও বেছে নিন। স্পিড 1.75× যোগ হলো'),
      ('Watched: an episode counts as watched once you reach the last 3 minutes (the credits) or 92 %, even after skipping through it. Press and hold an episode (TV: hold OK) to mark it watched or not watched', 'দেখা হয়েছে: শেষের ৩ মিনিট (ক্রেডিট) বা ৯২%-এ পৌঁছালেই পর্বটা দেখা হয়েছে ধরা হয়, টেনে টেনে দেখলেও। পর্বে চেপে ধরুন (টিভিতে OK চেপে ধরুন): দেখা হয়েছে চিহ্ন দিন বা তুলুন'),
      ('Chapters, like YouTube and Netflix: marks on the seek bar, a Chapters button and the chapter’s name next to the time; “Skip recap” / “Skip intro” jump past them, and in the end credits “Next episode” (TV: press OK)', 'চ্যাপ্টার, YouTube আর Netflix-এর মতো: সিক বারে দাগ, “চ্যাপ্টার” বোতাম আর সময়ের পাশে চলতি চ্যাপ্টারের নাম; রিক্যাপ / ইন্ট্রো চলার সময় “বাদ দিন” চাপলে পার হয়ে যায়, আর শেষের ক্রেডিটে “পরের পর্ব” (টিভিতে OK)'),
      ('Your languages first: Settings → Audio & subtitle languages — put languages in your order (e.g. English > Japanese > Bangla) and block the ones you never want (e.g. Hindi, Tamil). Star your favourite servers in Settings → servers: their copies come first', 'আপনার ভাষা আগে: সেটিংস → অডিও ও সাবটাইটেলের ভাষা — পছন্দের ক্রমে ভাষা সাজান (যেমন English > Japanese > বাংলা), যেগুলো কখনো চান না ব্লক করুন (যেমন হিন্দি, তামিল)। সেটিংসের সার্ভার তালিকায় প্রিয় সার্ভারে তারা দিন: তাদের কপি আগে আসবে'),
      ('Subtitles: press and hold them, then drag up or down (handy over burned-in text); the spot is remembered. On TV: ▲ / ▼ in the Subtitles menu', 'সাবটাইটেল: চেপে ধরে উপরে-নিচে টেনে সরান (ভিডিওর ভেতরের লেখার উপর পড়লে কাজে লাগে), জায়গা মনে থাকে। টিভিতে: সাবটাইটেল মেনুতে ▲ / ▼'),
      ('Audio and Subtitles now have their own buttons in the player', 'প্লেয়ারে অডিও আর সাবটাইটেলের এখন আলাদা বোতাম'),
      ('Settings → Intro sound: turn off the sound when the app opens', 'সেটিংস → শুরুর সাউন্ড: অ্যাপ খোলার শব্দ বন্ধ করা যায়'),
      ('Smoother while servers load: big title lists are read and saved in the background', 'সার্ভার লোড হওয়ার সময় আরও মসৃণ: বড় লিস্ট এখন পেছনে পড়া ও সেভ হয়'),
      ('Picture-in-picture: the small window keeps the picture size you chose (Fit / Crop / Stretch / 16:9 / 4:3), so nothing looks stretched; and opening another video pauses the one in the small window', 'ছোট উইন্ডো (PiP): ছোট উইন্ডো এখন প্লেয়ারে বাছাই করা মাপ (Fit / Crop / Stretch / 16:9 / 4:3) মানে, টানা টানা দেখায় না; আর একটা চলার সময় আরেকটা ভিডিও খুললে আগেরটা থেমে যায়'),
      ('Series: finished episodes show a ✓ and “Watched”, half-watched ones show how many minutes are left, and each season shows “3 / 8 episodes watched” with a bar per episode', 'সিরিজ: শেষ করা পর্বে ✓ আর "দেখা হয়েছে", অর্ধেক দেখা পর্বে কত মিনিট বাকি, আর প্রতিটা সিজনে "৩ / ৮ পর্ব দেখা হয়েছে" সাথে প্রতি পর্বের দাগ'),
      ('Share Janala now sends the janalabd.cv link', 'জানালা শেয়ার করলে এখন janalabd.cv লিংক যায়'),
      ('PC (Windows / Linux / Mac): play in your own player — VLC, PotPlayer, MPC-HC, MPC-BE, KMPlayer, mpv and more are found by themselves (Settings → Player), or pick any program. Inside Janala’s player, one click continues in that player from the same moment', 'PC (Windows / Linux / Mac): নিজের পছন্দের প্লেয়ারে চালান — VLC, PotPlayer, MPC-HC, MPC-BE, KMPlayer, mpv ইত্যাদি জানালা নিজেই খুঁজে নেয় (Settings → প্লেয়ার), বা যেকোনো প্রোগ্রাম বেছে দিন। জানালার প্লেয়ার থেকেও এক ক্লিকে একই জায়গা থেকে ওই প্লেয়ারে চালানো যায়'),
      ('Live TV: a channel now plays in a small player at the top and the channel list stays under it, like Normal Janala. Full screen only when you ask: the full-screen button, double-tap, OK on the picture, or pick the same channel again', 'লাইভ টিভি: চ্যানেল এখন উপরে ছোট প্লেয়ারে চলে, নিচে চ্যানেলের তালিকা থেকেই যায়, Normal জানালার মতো। বড় হবে শুধু আপনি চাইলে: ফুল স্ক্রিন বোতাম, দুইবার চাপ, ছবিতে OK, বা একই চ্যানেল আবার বাছলে'),
      ('Phone videos shot upright (camera, WhatsApp, reels) now play upright and fill the screen; the rotate button turns any video', 'খাড়া করে তোলা ভিডিও (ক্যামেরা, WhatsApp, রিলস) এখন খাড়াভাবেই পুরো স্ক্রিনে চলবে; ঘোরানোর বাটন দিয়ে যেকোনো ভিডিও ঘোরাতে পারবেন'),
      ('Customize: a row that is on but empty (Continue watching, Watch later, Favourites, Trending) now says why it isn’t on Home yet', 'Customize: কোনো সারি চালু থাকলেও খালি হলে (আবার দেখুন, পরে দেখব, পছন্দের, ট্রেন্ডিং) এখন লেখা থাকে কেন সেটা হোমে নেই'),
      ('Fixed: on some TVs Live TV and videos showed a broken, blocky picture. If a TV still shows it: Settings → Compatibility mode (or Audio / Subs while playing)', 'ঠিক করা হয়েছে: কিছু টিভিতে লাইভ টিভি আর ভিডিওর ছবি ভেঙে যাচ্ছিল। কোনো টিভিতে এখনো হলে: Settings → কম্প্যাটিবিলিটি মোড (বা চলার সময় অডিও / সাব থেকে)'),
      ('My videos: play any video on this phone or PC — movies you downloaded anywhere, camera videos, WhatsApp videos (Settings → My videos, or “Open with Janala”)', 'আমার ভিডিও: ফোন বা PC-র যেকোনো ভিডিও চালান — যেখান থেকেই নামানো সিনেমা, ক্যামেরার ভিডিও, WhatsApp-এর ভিডিও (Settings → আমার ভিডিও, বা “জানালা দিয়ে খুলুন”)'),
      ('Abroad or no BDIX? Janala still plays your own videos', 'বিদেশে আছেন বা BDIX নেই? জানালা তবুও আপনার নিজের ভিডিও চালাবে'),
      ('Your own subtitles on any video (.srt .ass .vtt), with timing −0.5 / +0.5 s and size', 'যেকোনো ভিডিওতে নিজের সাবটাইটেল (.srt .ass .vtt), সময় −০.৫ / +০.৫ সেকেন্ড আর মাপ ঠিক করার সুবিধাসহ'),
      ('Live TV shows only the channels that play on your internet: Janala quietly checks every channel on your ISP and hides the ones that don’t work (switch in Customize to see all)', 'লাইভ টিভিতে এখন শুধু আপনার ইন্টারনেটে চলা চ্যানেল: জানালা নিজে পেছনে আপনার ISP-তে প্রতিটা চ্যানেল যাচাই করে, যেগুলো চলে না সেগুলো লুকিয়ে ফেলে (Customize থেকে চাইলে সব দেখাতে পারবেন)'),
      ('Customize Home & Live TV: switch Home rows and Live TV categories on / off, and drag rows into your own order (e.g. Korean first) — on TV: OK on ⠿, move with ↑ ↓, OK again', 'হোম ও লাইভ টিভি সাজান: হোমের সারি আর লাইভ টিভির ক্যাটাগরি চালু/বন্ধ করুন, আর টেনে নিজের পছন্দমতো ক্রমে সাজান (যেমন কোরিয়ান সবার আগে) — TV-তে: ⠿ এ OK, ↑ ↓ দিয়ে সরান, আবার OK'),
      ('Release year and IMDb rating on every poster card', 'প্রতিটা পোস্টারে মুক্তির সাল আর IMDb রেটিং'),
      ('Smarter search: result count, Movies / Series filter, and it never says “not found” while titles are still loading', 'আরও স্মার্ট সার্চ: কয়টা পাওয়া গেল, মুভি / সিরিজ ফিল্টার, আর মুভি লোড হওয়ার সময় ভুল করে “পাওয়া যায়নি” দেখাবে না'),
      ('Faster Live TV search (about 7x on 6000+ channels, smooth on TV remotes) and player options at the bottom for easy TV remote use', 'আরও দ্রুত লাইভ টিভি সার্চ (৬০০০+ চ্যানেলে প্রায় ৭ গুণ, TV remote-এ স্মুথ) আর TV remote-এ সহজে চালানোর জন্য প্লেয়ারের অপশন নিচে'),
      ('Android TV Max Smoothness: catalog building & search now run on background Dart Isolates with O(1) instant title lookups and lightweight w185 TV posters — zero lag or remote stutter even on 2 GB RAM TVs', 'Android TV সর্বোচ্চ স্মুথনেস আপডেট: ক্যাটালগ সাজানো ও সার্চ এখন ব্যাকগ্রাউন্ড Isolate থ্রেডে চলবে, সাথে ইনস্ট্যান্ট O(1) লুকআপ ও হালকা w185 টিভি পোস্টার — ২ জিবি র‍্যাম টিভিতেও কোনো ল্যাগ ছাড়াই চলবে'),
      ('Android TV default 1080p playback: movies & episodes now pick smooth 1080p first on Android TV (great for 2 GB RAM TVs) — switch to 4K / Best or 720p anytime in Settings or the player Quality menu', 'Android TV-তে ডিফল্ট 1080p প্লেব্যাক: ২ জিবি র‍্যাম টিভিতে স্মুথ চলার জন্য Android TV-তে এখন অটোমেটিক 1080p আগে চালু হবে — চাইলে Settings বা প্লেয়ারের Quality মেনু থেকে যেকোনো সময় 4K বা 720p বেছে নিতে পারবেন'),
      ('Android TV / Google TV crash & rescan fix: much lower memory usage during library scans and background music so 2 GB RAM TVs stay rock-solid and never re-scan after finishing once', 'Android TV / Google TV ক্র্যাশ ও বারবার স্ক্যান ফিক্স: ২ জিবি র‍্যামের টিভিতে স্ক্যান ও থিম মিউজিকের মেমোরি ব্যবহার অনেক কমানো হয়েছে, তাই আর অ্যাপ ক্লোজ হবে না এবং একবার স্ক্যান শেষ হলে বারবার স্ক্যান করবে না'),
      ('Soft Background Theme Music with smart idle auto-pause & Low/Medium/High volume: enjoy relaxing jazz piano while browsing — auto-pauses during movies, Live TV, or after 2.5 min idle (1-tap mute in Home/sidebar & volume in Settings)', 'হালকা ব্যাকগ্রাউন্ড থিম মিউজিক (স্মার্ট অটো-পজ ও Low/Medium/High সাউন্ড): ব্রাউজ করার সময় মিষ্টি জ্যাজ পিয়ানো বাজবে — মুভি, লাইভ টিভি চালালে বা ২.৫ মিনিট অলস থাকলে অটো থেমে যাবে (১-ট্যাপ মিউট ও Settings-এ সাউন্ড কন্ট্রোল)'),
      ('Cleaner borderless sidebar & sleek dark scrollbars: refined PC/TV navigation rail and slim theme-aware dark scrollbars across all Janala themes', 'আরও ক্লিন বর্ডারলেস সাইডবার ও ডার্ক স্ক্রলবার: PC ও TV-র বাম মেনু আরও গোছানো করা হয়েছে এবং সব থিমের সাথে মানানসই স্লিম ডার্ক স্ক্রলবার যুক্ত হয়েছে'),
      ('Butter-smooth movie & series scrolling: posters now pre-load ahead of view with a larger RAM cache and visible-first loading so scrolling up and down stays instant with zero blank cards', 'আরও স্মুথ মুভি ও সিরিজ স্ক্রলিং: স্ক্রল করার আগেই পোস্টার প্রি-লোড হবে ও বড় RAM ক্যাশে জমা থাকবে, তাই উপরে-নিচে স্ক্রল করলে কোনো ল্যাগ বা ফাঁকা কার্ড দেখাবে না'),
      ('Live TV ♥ Favourites tab & in-player guide: tap ♥ on any channel (or long-press on TV) to save it — opening a channel from Favourites now keeps your Favourites list active right inside the player', 'লাইভ টিভিতে ♥ পছন্দের (Favourites) ট্যাব: যেকোনো চ্যানেলে ♥ ট্যাপ করে (বা TV-তে লং-প্রেস করে) সেভ করুন — পছন্দের তালিকা থেকে চ্যানেল চালালে প্লেয়ারের ভেতরেও শুধু আপনার পছন্দের চ্যানেলগুলোই দেখাবে'),
      ('Remove from Continue Watching (×) + Watch Trailer button: clear any item from Continue Watching in 1 tap (synced across devices) and preview official trailers right from any movie or series page', 'Continue Watching থেকে রিমুভ (×) ও Watch Trailer বাটন: ১ ট্যাপেই Continue Watching থেকে যেকোনো মুভি সরান (সব পেয়ার্ড ডিভাইসে সিংক হবে) এবং যেকোনো মুভি বা সিরিজের অফিসিয়াল ট্রেইলার দেখুন'),
      ('Cleaner Live TV & verified Sports channels: duplicate channels (like "T Sports (1080p)" / "T SPORTS" or "18.Independent TV") now merge into one card, off-air channels hide automatically per ISP on search, and Sports "See all" highlights active working channels in green with server IP', 'আরও পরিষ্কার লাইভ টিভি ও চালু স্পোর্টস চ্যানেল: ডুপ্লিকেট চ্যানেল (যেমন "T Sports (1080p)" / "T SPORTS" বা "18.Independent TV") এখন এক কার্ডে দেখাবে, সার্চে আপনার ISP-তে বন্ধ চ্যানেল অটো হাইড হবে, আর স্পোর্টস "সব দেখুন"-এ চালু চ্যানেল ও সার্ভার IP সবুজ রঙে দেখাবে'),
      ('Wi-Fi Hub Share for iPhone / iPad & Browsers: open Settings → Share on Wi-Fi on Android or PC, scan the QR with an iPhone camera, and watch BDIX movies & Live TV in Safari (or 1-tap VLC) — no Mac/PC required', 'iPhone / iPad ও ব্রাউজারের জন্য Wi-Fi Hub শেয়ার: Android বা PC-তে Settings → Wi-Fi শেয়ার চালু করে iPhone ক্যামেরা দিয়ে QR স্ক্যান করলেই Safari-তে (বা ১ ট্যাপে VLC-তে) BDIX মুভি ও লাইভ টিভি চলবে — কোনো Mac/PC ছাড়াই'),
      ('Cross-Device QR Sync (No Login, 100% Free): open Settings → Link Devices to pair your PC, Android phone/tablet & TV — Continue Watching, exact playback position, last episode & Watchlist sync automatically', 'ক্রস-ডিভাইস QR সিংক (লগইন ছাড়াই, ১০০% ফ্রি): Settings → ডিভাইস লিংক থেকে PC, Android ফোন/ট্যাবলেট আর TV পেয়ার করুন — Continue Watching, ঠিক যেখানে থেমেছিলেন, শেষ এপিসোড আর Watchlist অটোমেটিক সিংক থাকবে'),
      ('Voluntary Support Janala & Themes: all features stay 100% free forever — voluntary supporters unlock the Supporter badge & 5 extra app themes (OLED Black, BD Emerald, Royal Gold, Midnight Blue, AMOLED Violet) across every linked device', 'স্বেচ্ছায় সাপোর্ট ও এক্সট্রা থিম: সব ফিচার সবসময় ১০০% ফ্রি — স্বেচ্ছায় সাপোর্ট করলে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম (OLED Black, BD Emerald, Royal Gold, Midnight Blue, AMOLED Violet) আপনার সব পেয়ার্ড ডিভাইসে আনলক হবে'),
      ('Live TV polished: categories ordered cleanly (Sports, Bangla, News first), fixed team logo badges and LIVE NOW labels', 'লাইভ টিভি আরও গোছানো: ক্যাটাগরি সাজানো (Sports, Bangla, News আগে), টিম লোগো ব্যাজ ও LIVE NOW ব্যাজ ফিক্স'),
      ('Live Matches Now row on Home: whenever a Football or Cricket match is live (and a working sports channel is active on your internet), jump straight into the game in one tap', 'Home পেজে "এখন লাইভ খেলা": ফুটবল বা ক্রিকেট ম্যাচ লাইভ চললে (এবং আপনার ইন্টারনেটে স্পোর্টস চ্যানেল চালু থাকলে) এক ট্যাপেই সরাসরি খেলায় ঢুকে যান'),
      ('Live Cricket scores & schedule added alongside Football in Live TV — switch between Football & Cricket, tap Watch Live or set kickoff notifications', 'লাইভ টিভিতে ফুটবলের সাথে এখন লাইভ ক্রিকেট স্কোর ও শিডিউল — ফুটবল ও ক্রিকেট ট্যাবে সুইচ করে Watch Live বা নোটিফিকেশন সেট করুন'),
      ('Real kickoff notifications for Football matches on Android (works even when the app is closed) + switch What\'s new between English & বাংলা', 'Android-এ ফুটবল ম্যাচের আসল নোটিফিকেশন (অ্যাপ বন্ধ থাকলেও খেলা শুরুর ৫ মিনিট আগে জানাবে) + আপডেট পপআপে English ও বাংলা সুইচ'),
      ('Full Football schedule page (Live TV → See all): filter by league, see BD kickoff times, Watch Live in one tap, or save match reminders', 'পূর্ণাঙ্গ ফুটবল শিডিউল পেজ (লাইভ টিভি → সব দেখুন): লিগ অনুযায়ী ফিল্টার, বাংলাদেশ সময়ে খেলার সূচি, এক ট্যাপে Watch Live আর রিমাইন্ডার সেভ'),
      ('Live Football scores in Live TV: see live match scores at the top and tap any match to jump straight into a matching sports channel', 'লাইভ টিভিতে ফুটবল লাইভ স্কোর: উপরে এখন চলা ম্যাচের স্কোর দেখুন, আর যেকোনো ম্যাচে ক্লিক করলেই সংশ্লিষ্ট স্পোর্টস চ্যানেলে খেলা চালু হবে'),
      ('Windows: added a mic button in Live TV search to start Windows voice typing (Win+H) with one click', 'Windows: লাইভ টিভি সার্চে মাইক বাটন যোগ হয়েছে — এক ক্লিকেই Windows ভয়েস টাইপিং (Win+H) চালু হবে'),
      ('Live TV full-screen button on phones: rotate into landscape full screen with one tap even when auto-rotate is off', 'ফোনে লাইভ টিভিতে ফুল-স্ক্রিন বাটন: Auto-rotate বন্ধ থাকলেও এক ট্যাপেই ল্যান্ডস্কেপ ফুল-স্ক্রিনে দেখুন'),
      ('Faster, lighter server updates: uses the static server snapshot with small daily updates so servers stay reliable even at peak hours', 'আরও দ্রুত ও হালকা সার্ভার আপডেট: স্ট্যাটিক স্ন্যাপশট ও দৈনিক ছোট আপডেটের ফলে ব্যস্ত সময়েও সার্ভার তালিকা নির্বিঘ্নে লোড হবে'),
      ('Best print plays first: movies and episodes now pick 4K → 1080p → 720p → SD automatically, keeping CAM prints last (fastest server wins on a tie)', 'সেরা প্রিন্ট আগে চলবে: মুভি ও এপিসোডে এখন 4K → 1080p → 720p → SD আগে প্লে হবে, CAM প্রিন্ট সবার শেষে থাকবে (একই কোয়ালিটিতে ফাস্ট সার্ভার আগে)'),
      ('Picture-in-Picture on Android phones: tap the PiP button or press Home while watching to keep the video playing in a floating mini window', 'Android ফোনে Picture-in-Picture: দেখার সময় PiP বাটন বা Home চাপলে ছোট ভাসমান উইন্ডোতে ভিডিও চলতেই থাকবে'),
      ('Picture size modes like MX / VLC (Fit, Crop, Stretch, 16:9, 4:3) — films start on Fit, live TV on Stretch', 'MX / VLC-র মতো ছবির মাপ (Fit, Crop, Stretch, 16:9, 4:3) — মুভি শুরু হয় Fit-এ, লাইভ টিভি Stretch-এ'),
      ('Touch gestures & screen lock on Android phones: swipe left/right sides for brightness and volume, and lock the screen against stray touches', 'Android ফোনে জেসচার ও স্ক্রিন লক: বাম/ডান পাশে সোয়াইপ করে ব্রাইটনেস ও ভলিউম কমান-বাড়ান, আর স্ক্রিন লক করুন'),
      ('PC: drag rows, live TV categories and channel lists smoothly with the mouse', 'PC: মাউস দিয়ে ড্র্যাগ করে সারি, লাইভ টিভি ক্যাটাগরি ও চ্যানেল তালিকা সহজে স্ক্রল করুন'),
      ('Add your own server: Settings → Add a server — an IP, a web address or an IPTV (m3u) link', 'নিজের সার্ভার যোগ করুন: Settings → সার্ভার যোগ করুন — IP, ওয়েব ঠিকানা বা IPTV (m3u) লিংক'),
      ('Settings shows whether you have the newest version, and Check for updates finds it any time', 'Settings-এ দেখায় সর্বশেষ ভার্সন কিনা, আর "আপডেট আছে কিনা দেখুন" যেকোনো সময় খোঁজে'),
      ('Windows: updates install themselves — tap Download, the app closes and opens again in the new version', 'Windows: আপডেট নিজেই বসে যায় — ডাউনলোড চাপলে অ্যাপ বন্ধ হয়ে নতুন ভার্সনে আবার খোলে'),
      ('Closing and opening the app no longer starts the movie & series search over — big servers are read once, what was found is kept (TVs: once a day)', 'অ্যাপ বন্ধ করে আবার খুললে মুভি-সিরিজ খোঁজা আর শুরু থেকে হয় না — বড় সার্ভার একবারই পড়া হয়, যা পাওয়া গেছে থেকে যায় (TV-তে দিনে একবার)'),
      ('Smoother TV remote: one gentle scroll per press, lighter background work on TV boxes', 'TV রিমোট আরও মসৃণ: প্রতি চাপে একবার হালকা স্ক্রল, TV বক্সে পেছনের কাজ হালকা'),
      ('Android TV: the whole app works with the remote — posters, the banner, See all, filters and live channels light up and open with OK; in the player OK plays / pauses, ← → skip 10 s', 'Android TV: পুরো অ্যাপ রিমোটে চলে — পোস্টার, ব্যানার, সব দেখুন, ফিল্টার আর লাইভ চ্যানেল সিলেক্ট হয়, OK চাপলে খোলে; প্লেয়ারে OK = চালু / থামান, ← → ১০ সেকেন্ড'),
      ('IMDb Top 250: a Home row and a Movies filter when a server here keeps such a folder', 'IMDb টপ ২৫০: আপনার সার্ভারে এমন ফোল্ডার থাকলে Home-এ সারি আর মুভিতে ফিল্টার'),
      ('Quality button in the player: switch 4K / 1080p / 720p while watching — it carries on from the same moment', 'প্লেয়ারে কোয়ালিটি বাটন: দেখতে দেখতেই 4K / 1080p / 720p বদলান — যেখানে ছিলেন সেখান থেকেই চলবে'),
      ('My List: the bookmark at the top of Home — Watch later and Favourites in one place', 'আমার তালিকা: Home-এর উপরের বুকমার্কে চাপুন — পরে দেখব আর পছন্দের এক জায়গায়'),
      ('Live TV: turn the phone either way — channels and categories under the picture, or a see-through strip in landscape', 'লাইভ টিভি: ফোন যেভাবে খুশি ঘোরান — খাড়া রাখলে নিচে চ্যানেল, শোয়ালে ছবির উপর স্বচ্ছ সারি'),
      ('Updates inside the app: tap Update, it downloads and installs — no browser', 'অ্যাপের ভেতরেই আপডেট: "আপডেট" চাপলে নিজেই নামিয়ে ইনস্টল — ব্রাউজার লাগে না'),
      ('About 1000 BDIX servers built in — found on the first open', 'প্রায় ১০০০ BDIX সার্ভার অ্যাপের ভেতরেই — প্রথমবার খুললেই খুঁজে নেয়'),
      ('Brand-new Janala Next: native, much faster on phones', 'একদম নতুন জানালা Next — ফোনে আগের চেয়ে অনেক দ্রুত'),
      ('Servers are found once and saved per internet (ISP) — no scanning every time', 'সার্ভার একবার খুঁজে আপনার ইন্টারনেটের (ISP) নামে সেভ থাকে — বারবার স্ক্যান নেই'),
      ('Movies, series and live TV lists open instantly', 'মুভি, সিরিজ আর লাইভ টিভির তালিকা সাথে সাথে খুলে যায়'),
      ('Built-in player plays MKV, HEVC and every sound format; or pick MX Player / VLC', 'নিজস্ব প্লেয়ারে MKV, HEVC সব চলে — চাইলে MX Player / VLC বেছে নিন'),
      ('Watch later, Favourites and Continue watching', 'Watch later, Favourite আর যেখানে থেমেছিলেন সেখান থেকে দেখা'),
      ('Search by name, year (e.g. 2025) or Bangla, Hindi, Korean…', 'নাম, সাল (যেমন 2025) বা Bangla, Hindi, Korean দিয়ে খুঁজুন'),
    ];

void _open(String url) => openUrl(url);

class WhatsNew {
  /// call once the home screen is up: the update note first (once), then a quiet check for a newer build
  static Future<void> run(BuildContext context) async {
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (!context.mounted) return;
    if (Engine.prefs.getString('news-seen') != kNewsId) {
      await show(context);
      Engine.prefs.setString('news-seen', kNewsId);
    }
    if (context.mounted) await _checkUpdate(context);
  }

  /// the "what's new" card (also from Settings → version, any time)
  static Future<void> show(BuildContext context) => showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'close',
        barrierColor: Colors.black.withValues(alpha: 0.8),
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, __, ___) => const _NewsCard(),
        transitionBuilder: (_, a, __, child) {
          final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack);
          return FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(c), child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(c), child: child)),
          );
        },
      );

  /// on every app start (at most every 10 minutes); a tiny file from GitHub, nothing from Cloudflare
  /// the newest build number and version on the release (asked once per app run); null if unreachable
  static Future<(int, String)?>? _newest;
  static Future<(int, String)?> newest() => _newest ??= () async {
        try {
          final r = await http.get(Uri.parse('$_latestUrl?t=${DateTime.now().millisecondsSinceEpoch}')).timeout(const Duration(seconds: 10));
          if (r.statusCode != 200) return null;
          final j = jsonDecode(r.body) as Map<String, dynamic>;
          return ((j['build'] as num?)?.toInt() ?? 0, '${j['version'] ?? ''}');
        } catch (_) {
          _newest = null; // offline: ask again next time Settings opens
          return null;
        }
      }();

  /// Settings → "Check for updates": asks right now, and offers a version even if "Later" was tapped for it
  /// a small card: a spinner while asking, then a tick ("newest"), or the update itself, or "no internet"
  static Future<void> checkNow(BuildContext context) async {
    final state = ValueNotifier<String>('checking'); // checking | latest | offline
    final shown = Completer<void>();
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (c) {
        if (!shown.isCompleted) shown.complete();
        return ValueListenableBuilder<String>(valueListenable: state, builder: (_, st, __) => _CheckCard(st));
      },
    );
    final t0 = DateTime.now();
    _newest = null; // ask fresh
    final n = await newest();
    // the spinner shows for a moment even on a fast line (a flash looks like a glitch)
    final left = const Duration(milliseconds: 900) - DateTime.now().difference(t0);
    if (left > Duration.zero) await Future<void>.delayed(left);
    await shown.future;
    if (!context.mounted) return;
    if (n != null && kBuild > 0 && n.$1 > kBuild) {
      Navigator.of(context, rootNavigator: true).pop(); // the update card takes over
      await _checkUpdate(context, asked: true);
      return;
    }
    state.value = n == null ? 'offline' : 'latest';
  }

  static Future<void> _checkUpdate(BuildContext context, {bool asked = false}) async {
    void say(String en, String bn) {
      if (asked && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t(en, bn))));
    }

    if (kBuild <= 0 || kIsWeb) return say('Updates come with official builds only', 'আপডেট শুধু অফিসিয়াল বিল্ডে আসে');
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!asked && now - (Engine.prefs.getInt('update-checked') ?? 0) < 10 * 60 * 1000) return;
    try {
      final r = await http.get(Uri.parse('$_latestUrl?t=$now')).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return say("Couldn't check — try again later", 'এখন দেখা গেল না — পরে আবার চেষ্টা করুন');
      Engine.prefs.setInt('update-checked', now);
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final latest = (j['build'] as num?)?.toInt() ?? 0;
      if (latest <= kBuild) return say('You have the newest version', 'সর্বশেষ ভার্সনই আছে');
      if (!asked && Engine.prefs.getInt('update-skipped') == latest) return;
      if (!context.mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => ValueListenableBuilder<String>(
          valueListenable: AppState.lang,
          builder: (_, __, ___) => AlertDialog(
            backgroundColor: ink900,
            icon: const Icon(Icons.system_update_rounded, color: brand, size: 36),
            title: Row(children: [
              Expanded(child: Text(t('A new version is out', 'নতুন ভার্সন এসেছে'))),
              const SizedBox(width: 8),
              const PopupLangToggle(),
            ]),
            content: Text(isAndroidApp
                ? t('Download it and install over this one — your lists and settings stay.', 'নামিয়ে এটার উপরেই ইনস্টল করুন — আপনার তালিকা আর সেটিংস থেকে যাবে।')
                : Platform.isWindows
                    ? t('It downloads, the app closes and opens again in the new version — your lists and settings stay.', 'নামানো হবে, তারপর অ্যাপ বন্ধ হয়ে নতুন ভার্সনে আবার খুলবে — আপনার তালিকা আর সেটিংস থেকে যাবে।')
                    : t('Download the new ZIP and unzip it over this folder — your lists and settings stay.', 'নতুন ZIP নামিয়ে এই ফোল্ডারের উপরেই খুলুন — আপনার তালিকা আর সেটিংস থেকে যাবে।')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Later', 'পরে'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Download', 'ডাউনলোড'))),
            ],
          ),
        ),
      );
      if (go == true) {
        // Windows / Mac: the new ZIP opens in the browser (replace the folder); Android installs inside the app
        if (!isAndroidApp && Platform.isWindows && context.mounted) {
          await _downloadAndInstall(context);
        } else if (!isAndroidApp) {
          await openUrl('https://janala.janala-bd.workers.dev/download/next/Janala-Next-Windows.zip');
        } else if (context.mounted) {
          await _downloadAndInstall(context);
        }
      } else {
        Engine.prefs.setInt('update-skipped', latest);
      }
    } catch (_) {
      // offline / GitHub unreachable: try again next time
      say('No internet — try again later', 'ইন্টারনেট নেই — পরে আবার চেষ্টা করুন');
    }
  }
}

const _ch = MethodChannel('net.janala.next/update');
const _apkBase = 'https://github.com/shamim0183/janala/releases/download/next-beta/';

/// the new APK downloads inside the app (progress bar), then Android's own install screen opens —
/// no browser. Lists and settings stay (same Janala key).
Future<void> _downloadAndInstall(BuildContext context) async {
  final progress = ValueNotifier<double?>(0);
  final state = ValueNotifier<String>('downloading');
  File? file;
  Future<void> install() async {
    if (Platform.isWindows) return _replaceAndRestart(file!);
    final r = await _ch.invokeMethod<String>('install', {'path': file!.path});
    state.value = r == 'permission' ? 'permission' : 'installing';
  }

  // sleek, compact progress & install card (proportional typography, never oversized Material title)
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => ValueListenableBuilder<String>(
      valueListenable: state,
      builder: (_, st, __) => Dialog(
        backgroundColor: const Color(0xFF14141B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: (st == 'failed' ? Colors.amber : brand).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    st == 'downloading' ? Icons.downloading_rounded : st == 'failed' ? Icons.error_outline_rounded : Icons.system_update_rounded,
                    color: st == 'failed' ? Colors.amber : brand,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    st == 'downloading'
                        ? t('Downloading update…', 'আপডেট নামানো হচ্ছে…')
                        : st == 'failed'
                            ? t("Couldn't download", 'নামানো গেল না')
                            : t('Ready to install', 'ইনস্টলের জন্য তৈরি'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFFF4F4F5)),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              if (st == 'downloading')
                ValueListenableBuilder<double?>(
                  valueListenable: progress,
                  builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(value: v, minHeight: 6, color: brand, backgroundColor: Colors.white12),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [
                      Text(t('Please wait…', 'অপেক্ষা করুন…'), style: const TextStyle(fontSize: 12, color: Colors.white54)),
                      const Spacer(),
                      Text(
                        v == null ? '' : '${bnNum((v * 100).round())}%',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white70, fontFeatures: [FontFeature.tabularFigures()]),
                      ),
                    ]),
                  ]),
                )
              else
                Text(
                  st == 'permission'
                      ? t('Allow installs from Janala Next, come back and tap Install.', 'Janala Next-কে ইনস্টলের অনুমতি দিন, ফিরে এসে "ইনস্টল করুন" চাপুন।')
                      : st == 'failed'
                          ? t('Check your internet and try again, or download in browser.', 'ইন্টারনেট দেখে আবার চেষ্টা করুন, অথবা ব্রাউজারে ডাউনলোড করুন।')
                          : Platform.isWindows
                              ? t('Closing and opening again in the new version…', 'বন্ধ হয়ে নতুন ভার্সনে আবার খুলছে…')
                              : t('Tap Install on the next screen — your lists and settings stay.', 'পরের স্ক্রিনে Install চাপুন — আপনার তালিকা আর সেটিংস থেকে যাবে।'),
                  style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFFD4D4D8)),
                ),
              if (st != 'downloading') ...[
                const SizedBox(height: 14),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Close', 'বন্ধ করুন'), style: const TextStyle(fontSize: 13))),
                  if (st == 'failed') ...[
                    const SizedBox(width: 6),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white12, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                      onPressed: () {
                        Navigator.pop(c);
                        _open('https://janala.janala-bd.workers.dev');
                      },
                      child: Text(t('Browser', 'ব্রাউজার'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ],
                  if (st == 'permission' || (st == 'installing' && !Platform.isWindows)) ...[
                    const SizedBox(width: 6),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
                      onPressed: install,
                      child: Text(t('Install', 'ইনস্টল করুন'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ]),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
  try {
    final String name;
    if (Platform.isWindows) {
      name = 'Janala-Next-Windows.zip';
    } else {
      final abi = await _ch.invokeMethod<String>('abi') ?? '';
      name = abi.contains('arm64') ? 'Janala-Next-arm64.apk' : 'Janala-Next-armv7.apk';
    }
    final dir = await getTemporaryDirectory();
    file = File('${dir.path}/janala-next-update.${Platform.isWindows ? 'zip' : 'apk'}');
    final res = await http.Client().send(http.Request('GET', Uri.parse('$_apkBase$name')));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    final total = res.contentLength ?? 0;
    var got = 0;
    final sink = file.openWrite();
    await for (final chunk in res.stream) {
      sink.add(chunk);
      got += chunk.length;
      progress.value = total > 0 ? got / total : null;
    }
    await sink.close();
    state.value = 'installing';
    await install();
  } catch (_) {
    state.value = 'failed';
  }
}

/// Windows: see engine/win_update.dart — a PowerShell step started on its own puts the new version in
/// place after this app closes, and opens it again.
Future<void> _replaceAndRestart(File zip) async {
  final exe = Platform.resolvedExecutable;
  final tmp = zip.parent.path;
  final script = File('$tmp${Platform.pathSeparator}janala-next-update.ps1');
  await script.writeAsString(winUpdateScript(
    zip: zip.path,
    dir: File(exe).parent.path,
    exe: exe,
    waitPid: pid,
    log: '${Platform.environment['TEMP'] ?? tmp}${Platform.pathSeparator}janala-next-update.log',
    onFail: 'https://janala.janala-bd.workers.dev/download/next/Janala-Next-Windows.zip',
  ));
  await winUpdateLaunch(script.path);
  await Future<void>.delayed(const Duration(milliseconds: 600)); // let it start before this app goes
  exit(0);
}

class _NewsCard extends StatefulWidget {
  const _NewsCard();
  @override
  State<_NewsCard> createState() => _NewsCardState();
}

class _NewsCardState extends State<_NewsCard> with SingleTickerProviderStateMixin {
  // the points appear one after another
  late final _a = AnimationController(vsync: this, duration: Duration(milliseconds: 300 + 90 * (_points.length + 1)))..forward();

  @override
  void dispose() {
    _a.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// TV remote / keyboard: the card holds the focus (nothing behind it moves).
  /// ▲▼ scroll, ◀▶ English / বাংলা, OK = "See more", then close. Back closes (the dialog's own pop).
  final _scroll = ScrollController();
  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      if (_scroll.hasClients) {
        final p = _scroll.position;
        final step = p.viewportDimension * 0.4 * (k == LogicalKeyboardKey.arrowDown ? 1 : -1);
        _scroll.animateTo((p.pixels + step).clamp(0.0, p.maxScrollExtent), duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      setState(() => _bn = k == LogicalKeyboardKey.arrowRight);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.gameButtonA) {
      if (!_more && _points.length > _first) {
        setState(() => _more = true);
      } else {
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// the first few points show; the rest open with "See more" (a short card, not a wall of text)
  static const _first = 4;
  bool _more = false;
  bool _bn = false;
  String _L(String en, String bn) => _bn ? bn : en;

  Widget _stagger(int i, Widget child) {
    final n = _points.length + 1;
    final start = (i / (n + 2)).clamp(0.0, 1.0);
    final anim = CurvedAnimation(parent: _a, curve: Interval(start, (start + 0.35).clamp(0.0, 1.0), curve: Curves.easeOut));
    return FadeTransition(opacity: anim, child: SlideTransition(position: Tween(begin: const Offset(-0.04, 0), end: Offset.zero).animate(anim), child: child));
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: w < 640 ? w - 28 : 600,
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
          decoration: BoxDecoration(
            color: ink900,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            boxShadow: [BoxShadow(color: brand.withValues(alpha: 0.25), blurRadius: 60, spreadRadius: -10)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // brand stripe
            Container(height: 4, decoration: const BoxDecoration(gradient: LinearGradient(colors: [brand, amber, bdGreen]))),
            // Pinned header: always visible at top with EN | বাংলা toggle
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(_L('NEW UPDATE', 'নতুন আপডেট'), style: TextStyle(fontFamily: _bn ? 'HindSiliguri' : 'Inter', color: amber, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final (isBn, lbl) in [(false, 'EN'), (true, 'বাংলা')])
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => setState(() => _bn = isBn),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
                            decoration: BoxDecoration(
                              color: _bn == isBn ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(lbl, style: TextStyle(fontFamily: isBn ? 'HindSiliguri' : 'Inter', fontSize: 11, fontWeight: FontWeight.w800, color: _bn == isBn ? Colors.black : Colors.white70)),
                          ),
                        ),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [brand, amber]),
                      boxShadow: [BoxShadow(color: brand.withValues(alpha: 0.35), blurRadius: 12)],
                    ),
                    child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_L("What's new in Janala", 'জানালায় নতুন যা এসেছে'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: _bn ? 'HindSiliguri' : 'Inter', fontSize: 18.5, fontWeight: FontWeight.w800, color: const Color(0xFFF4F4F5))),
                      Text(_L('Made from your feedback', 'আপনাদের মতামত থেকেই এই আপডেট'), style: TextStyle(fontFamily: _bn ? 'HindSiliguri' : 'Inter', color: Colors.white54, fontSize: 12)),
                    ]),
                  ),
                ]),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ClipRect(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      switchInCurve: Curves.easeOutQuart,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) {
                        final isIncoming = child.key == ValueKey(_bn);
                        final begin = _bn
                            ? (isIncoming ? const Offset(0.14, 0) : const Offset(-0.14, 0))
                            : (isIncoming ? const Offset(-0.14, 0) : const Offset(0.14, 0));
                        return FadeTransition(
                          opacity: anim,
                          child: SlideTransition(position: Tween(begin: begin, end: Offset.zero).animate(anim), child: child),
                        );
                      },
                      child: Column(
                        key: ValueKey(_bn),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < (_more ? _points.length : _first.clamp(0, _points.length)); i++)
                            _stagger(
                              i,
                              Container(
                                margin: const EdgeInsets.only(bottom: 5),
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                decoration: BoxDecoration(color: i.isEven ? Colors.white.withValues(alpha: 0.035) : null, borderRadius: BorderRadius.circular(12)),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 7, right: 10),
                                    width: 6.5,
                                    height: 6.5,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(colors: [brand, amber]),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      _L(_points[i].$1, _points[i].$2),
                                      style: TextStyle(fontFamily: _bn ? 'HindSiliguri' : 'Inter', fontSize: 13.5, height: _bn ? 1.58 : 1.48, color: const Color(0xFFE4E4E7)),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!_more && _points.length > _first)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: amber, padding: const EdgeInsets.symmetric(horizontal: 10)),
                        onPressed: () => setState(() => _more = true),
                        icon: const Icon(Icons.expand_more_rounded, size: 20),
                        label: Text(t('See ${_points.length - _first} more', 'আরও ${bnNum(_points.length - _first)}টা দেখুন'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  const SizedBox(height: 12),
                  _stagger(
                    _points.length,
                    // the whole box opens the group (tap), the QR is for another phone; no extra button
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.of(context).pop();
                          _open(telegram);
                        },
                        child: Ink(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.3)),
                            gradient: LinearGradient(colors: [const Color(0xFF0EA5E9).withValues(alpha: 0.16), const Color(0xFF0EA5E9).withValues(alpha: 0.05)]),
                          ),
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                              child: Image.asset('assets/telegram-qr.png', width: 72, height: 72, filterQuality: FilterQuality.none),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(t('Problem? Tell us on Telegram', 'কোনো সমস্যা হলে Telegram-এ জানান'),
                                    style: const TextStyle(fontWeight: FontWeight.w800, height: 1.25)),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(color: const Color(0xFF0EA5E9).withValues(alpha: 0.22), borderRadius: BorderRadius.circular(99)),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.send_rounded, size: 15, color: Color(0xFF7DD3FC)),
                                    const SizedBox(width: 6),
                                    Text(t('Open group', 'গ্রুপে যান'), style: const TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w700, fontSize: 13)),
                                  ]),
                                ),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  if (Engine.tv) ...[
                    const SizedBox(height: 12),
                    Text(
                      _L('Remote: ▲ ▼ read · ◀ ▶ English / বাংলা · OK ${!_more && _points.length > _first ? 'see more' : 'close'}',
                          'রিমোট: ▲ ▼ পড়ুন · ◀ ▶ English / বাংলা · OK ${!_more && _points.length > _first ? 'আরও দেখুন' : 'বন্ধ'}'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: _bn ? 'HindSiliguri' : 'Inter', color: Colors.white54, fontSize: 12.5),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(t('OK', 'ঠিক আছে'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ),
    );
  }
}

class _CheckCard extends StatelessWidget {
  const _CheckCard(this.state);
  final String state;
  @override
  Widget build(BuildContext context) {
    final (Widget icon, String title, String sub) = switch (state) {
      'latest' => (
          const _Pop(child: CircleAvatar(radius: 34, backgroundColor: Color(0x3322C55E), child: Icon(Icons.check_rounded, color: bdGreen, size: 44))),
          t('You have the newest version', 'সর্বশেষ ভার্সন আছে'),
          'Janala Next $kVersion',
        ),
      'offline' => (
          const _Pop(child: CircleAvatar(radius: 34, backgroundColor: Color(0x33F59E0B), child: Icon(Icons.wifi_off_rounded, color: amber, size: 38))),
          t("Couldn't check", 'এখন দেখা গেল না'),
          t('Check the internet and try again', 'ইন্টারনেট দেখে আবার চেষ্টা করুন'),
        ),
      _ => (
          const SizedBox(width: 68, height: 68, child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 5, color: brand, strokeCap: StrokeCap.round))),
          t('Checking for updates…', 'আপডেট খোঁজা হচ্ছে…'),
          'Janala Next $kVersion',
        ),
    };
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 320,
          decoration: BoxDecoration(
            color: ink900,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            boxShadow: [BoxShadow(color: brand.withValues(alpha: 0.25), blurRadius: 60, spreadRadius: -10)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(height: 5, decoration: const BoxDecoration(gradient: LinearGradient(colors: [brand, amber, bdGreen]))),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Column(key: ValueKey(state), mainAxisSize: MainAxisSize.min, children: [
                  icon,
                  const SizedBox(height: 16),
                  Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
                  const SizedBox(height: 20),
                  if (state != 'checking')
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        autofocus: true,
                        style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(t('OK', 'ঠিক আছে')),
                      ),
                    )
                  else
                    const SizedBox(height: 48),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// the tick / icon grows in with a little bounce
class _Pop extends StatelessWidget {
  const _Pop({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.4, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.elasticOut,
        builder: (_, v, c) => Transform.scale(scale: v, child: c),
        child: child,
      );
}
// retry gradle 429
