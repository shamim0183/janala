/**
 * "What's new" card, in Bangla, shown once after each update. Ends with where to report a
 * problem: the Telegram group (the box opens it on phones; a QR code on TVs — point the phone camera at it).
 * To show a new list after the next update, change NEWS_ID and the points below (newest first;
 * keep the biggest older ones too, for people who skipped an update).
 */
import { Send, Sparkles } from 'lucide-react';
import { getCurrentFocusKey, ROOT_FOCUS_KEY, setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { useEffect, useRef, useState } from 'react';
import { guardBack, openUrl } from '../lib/native';
import { isTV } from '../lib/platform';
import { settings } from '../lib/settings';
import { Button, Zone } from './ui';

const NEWS_ID = '2026-12-27e';
const TELEGRAM = 'https://t.me/+81JRX2cBNJFhNWM1';
const SEEN = 'janala:news-seen';
/** the first few points show; the rest open with "আরও দেখুন" */
const FIRST = 4;

/** open the card again (Settings → tap the version) */
export function showWhatsNew() {
  window.dispatchEvent(new Event('janala:whats-new'));
}

/** [English, Bangla] — shown in the app's language */
const POINTS: [string, string][] = [
  ['Android: live TV no longer closes the app when the internet stops for a moment or after a long pause, and the video goes on when the phone is short of memory (needs the new APK)', 'Android: নেট একটু আটকে গেলে বা অনেকক্ষণ পজ করে রাখলে লাইভ টিভি আর অ্যাপ বন্ধ করে দেয় না, আর ফোনের মেমোরি কমে গেলেও ভিডিও চলতে থাকে (নতুন APK লাগবে)'],
  ['Android: a phone, WhatsApp or Messenger call pauses the video, and it goes on after the call (needs the new APK)', 'Android: ফোন, WhatsApp বা Messenger-এ কল এলে ভিডিও থেমে যায়, কল শেষে নিজে থেকেই আবার চলে (নতুন APK লাগবে)'],
  ['PC: Live TV and other pages no longer stop with an error when Janala updated itself while its window was open', 'পিসি: জানালা খোলা থাকা অবস্থায় আপডেট হলে লাইভ টিভি বা অন্য পেজে আর error আসে না, নিজেই নতুন ভার্সনে খুলে যায়'],
  ['Live TV on phones: the ✕ and full-screen buttons of the small player hide after 5 seconds; tap the picture to see them again', 'ফোনে লাইভ টিভি: ছোট প্লেয়ারের ✕ আর ফুল স্ক্রিন বোতাম ৫ সেকেন্ড পর লুকিয়ে যায়, ছবিতে একবার চাপলে আবার আসে'],
  ['The box for writing feedback is much bigger, so a long message is easy to write, read and edit', 'মতামত লেখার বক্স অনেক বড় হয়েছে, লম্বা লেখাও সহজে লেখা, পড়া আর ঠিক করা যায়'],
  ['Live TV on Samsung, LG and Android TV: just ↑ ↓ on the remote changes the channel, no menu needed. The channels of your category show at the side: hold ↑ ↓ to run to one far away, ← → changes the category, OK plays at once', 'Samsung, LG ও Android টিভিতে লাইভ টিভি: রিমোটের ↑ ↓ চাপলেই চ্যানেল বদলায়, মেনু খুলতে হয় না। পাশে আপনার ক্যাটাগরির চ্যানেলগুলো দেখায়: দূরের চ্যানেলে যেতে ↑ ↓ চেপে ধরুন, ← → চাপলে ক্যাটাগরি বদলায়, OK চাপলে সাথে সাথে চলে'],
  ['Phones: the bottom menu has bigger icons and names, and small buttons (♥ on Live TV channels, categories, “See all”) are easier to tap', 'ফোনে নিচের মেনুর আইকন আর লেখা বড় হয়েছে, আর ছোট বোতামগুলো (লাইভ টিভি চ্যানেলের ♥, ক্যাটাগরি, “সব দেখুন”) এখন সহজে চাপা যায়'],
  ['Continue watching: what you played last comes first, and a series stays there until its last episode. Open it and the big button goes on with the right episode', '“আবার দেখুন”: শেষ যেটা চালিয়েছেন সেটা সবার আগে, আর সিরিজের শেষ পর্ব পর্যন্ত সিরিজটা ওখানেই থাকে। খুললে বড় বোতামেই ঠিক পর্বটা চালু হয়'],
  ['Live TV: finding the channels that play on your internet is much faster', 'লাইভ টিভি: আপনার ইন্টারনেটে কোন চ্যানেল চলে তা খোঁজা এখন অনেক ফাস্ট'],
  ['Android: if the app is closed while a video is open, your place in it is kept (new app version 0.46)', 'Android: ভিডিও চলা অবস্থায় অ্যাপ বন্ধ হয়ে গেলেও কোথায় ছিলেন মনে থাকে (নতুন অ্যাপ ভার্সন 0.46)'],
  ['Live TV full screen on Android: the Audio and Subtitles buttons show only when the channel has more than one audio or has subtitles, so the player is cleaner (new app version 0.45)', 'Android-এ লাইভ টিভি ফুল স্ক্রিন: চ্যানেলে একাধিক অডিও বা সাবটাইটেল থাকলে তবেই অডিও আর সাবটাইটেল বোতাম দেখা যায়, তাই প্লেয়ার আরও পরিষ্কার (নতুন অ্যাপ ভার্সন 0.45)'],
  ['Live TV categories sorted again: Bangladesh shows only Bangladeshi channels, Kolkata’s Bangla channels are in India Bangla, the English tab is back, and movies have three tabs: Bangla, Hindi and English', 'লাইভ টিভির ট্যাব আবার গোছানো: “বাংলাদেশ” ট্যাবে শুধু বাংলাদেশের চ্যানেল, কলকাতার চ্যানেল “ভারতীয় বাংলা”-তে, “ইংরেজি” ট্যাব ফিরেছে, আর মুভির তিনটা আলাদা ট্যাব: বাংলা, হিন্দি, ইংরেজি'],
  ['Anonymous statistics (if you have them on) now count the time in full screen and Live TV correctly. If you switched them off, they stay off: Settings → Anonymous statistics', 'নাম-পরিচয়হীন পরিসংখ্যান (চালু থাকলে) এখন ফুল স্ক্রিন আর লাইভ টিভির সময়ও ঠিকমতো গোনে। আপনি বন্ধ করে থাকলে বন্ধই আছে: Settings → নাম-পরিচয়হীন পরিসংখ্যান'],
  ['The check of BDIX servers no longer gets stuck half-way when one server never finishes answering, and it is faster (fastest on Android phones with the new app version 0.44)', 'BDIX সার্ভার চেক আর মাঝপথে আটকে থাকে না (কোনো সার্ভার উত্তর শেষ না করলেও বাকিগুলো চলতে থাকে), আর আগের চেয়ে দ্রুত (Android ফোনে সবচেয়ে দ্রুত নতুন অ্যাপ ভার্সন 0.44-এ)'],
  ['Live TV full screen on phones and tablets: the Channels button is now at the right edge, easy to reach with the thumb (Android: new app version 0.44)', 'ফোন ও ট্যাবে লাইভ টিভি ফুল স্ক্রিন: “চ্যানেল” বোতাম এখন একদম ডানে, আঙুলে সহজে পৌঁছায় (Android-এ নতুন অ্যাপ ভার্সন 0.44)'],
  ['Android phone: movies and episodes now download inside Janala, no browser. The download goes on when you close the app, and the file plays without internet from Downloads (new app version 0.43)', 'Android ফোন: মুভি আর এপিসোড এখন জানালার ভেতরেই ডাউনলোড হয়, ব্রাউজার খোলে না। অ্যাপ বন্ধ করলেও ডাউনলোড চলতে থাকে, আর নামানো ফাইল “ডাউনলোডস” থেকে ইন্টারনেট ছাড়াই চলে (নতুন অ্যাপ ভার্সন 0.43)'],
  ['Live TV full screen: the channel list always has a Favourites tab, and every channel there has a ♥ to add or remove it (Android: new app version 0.43)', 'লাইভ টিভি ফুল স্ক্রিন: চ্যানেলের তালিকায় এখন সবসময় “পছন্দের” ট্যাব থাকে, আর তালিকাতেই প্রতিটা চ্যানেলের পাশে ♥ চেপে যোগ বা বাদ দেওয়া যায় (Android: নতুন অ্যাপ ভার্সন 0.43)'],
  ['Live TV full screen on Android: the picture is no longer a small box in the middle on some channels (new app version 0.42)', 'Android-এ লাইভ টিভি ফুল স্ক্রিন: কিছু চ্যানেলে ছবি আর মাঝখানে ছোট হয়ে থাকে না (নতুন অ্যাপ ভার্সন 0.42)'],
  ['Live TV full screen: the channel list hides by itself when you don’t touch it for 5 seconds', 'লাইভ টিভি ফুল স্ক্রিন: চ্যানেল তালিকা ৫ সেকেন্ড না ছুঁলে নিজে থেকে লুকিয়ে যায়'],
  ['Trailer: when it ends you see “Watch again” instead of other YouTube videos', 'ট্রেইলার শেষ হলে YouTube-এর অন্য ভিডিওর বদলে “আবার দেখুন” আসে'],
  ['Home on tablet and PC: with the big banner switched off, the first row is no longer cut at the top', 'ট্যাবলেট ও PC-তে হোম: বড় ব্যানার বন্ধ রাখলে প্রথম সারির পোস্টার আর উপরে কাটা পড়ে না'],
  ['Live TV on Android: leaving full screen no longer throws you back into it, and changing channel stays in full screen (new app version 0.41)', 'Android-এ লাইভ টিভি: ফুল স্ক্রিন থেকে বের হলে আর নিজে থেকে আবার ফুল স্ক্রিন হয় না, আর চ্যানেল বদলালে ফুল স্ক্রিনেই থাকে (নতুন অ্যাপ ভার্সন 0.41)'],
  ['Live TV full screen: the volume bar no longer covers the next-channel button', 'লাইভ টিভি ফুল স্ক্রিন: ভলিউম বার আর পরের চ্যানেলের বাটন ঢেকে দেয় না'],
  ['Live TV: your favourites and the Bangla channels are checked first, the check goes on slowly while you watch, and a channel that gave no picture is dimmed', 'লাইভ টিভি: পছন্দের আর বাংলা চ্যানেল আগে চেক হয়, দেখার সময়ও চেক ধীরে চলতে থাকে, আর যে চ্যানেলে ছবি আসেনি সেটা ঝাপসা দেখায়'],
  ['Android, Live TV full screen: the player no longer closes and opens again by itself. Another server is tried inside the open player, a channel that is off says so, and the app no longer freezes when a stream hangs (new app version 0.40)', 'Android, লাইভ টিভি ফুল স্ক্রিন: প্লেয়ার আর নিজে নিজে বন্ধ হয়ে বারবার খোলে না। খোলা প্লেয়ারেই অন্য সার্ভার চেষ্টা হয়, চ্যানেল বন্ধ থাকলে লেখা দেখায়, আর stream আটকে গেলে অ্যাপ জমে যায় না (নতুন অ্যাপ ভার্সন 0.40)'],
  ['Series: every episode has its own download button beside it', 'সিরিজ: এখন প্রতিটা এপিসোডের পাশেই আলাদা ডাউনলোড বাটন'],
  ['Android player: after locking and unlocking the phone the picture really comes back, not only the sound (new app version 0.39)', 'Android প্লেয়ার: ফোন লক করে খুললে শুধু শব্দ নয়, ছবিও ঠিকমতো ফিরে আসে (নতুন অ্যাপ ভার্সন 0.39)'],
  ['Live TV on the phone: the small player stays exactly in place while you scroll, the page no longer slides sideways, and the channel name no longer covers the picture', 'ফোনে লাইভ টিভি: স্ক্রল করলে ছোট প্লেয়ার একদম জায়গায় থাকে, পেজ আর ডানে-বামে সরে না, আর ছবির উপর চ্যানেলের নাম থাকে না'],
  ['Live TV: a channel that doesn’t start in the small player moves to another server sooner. The “2×” note while you hold the picture is smaller and higher up (Android player: new app version 0.39)', 'লাইভ টিভি: ছোট প্লেয়ারে কোনো চ্যানেল চালু না হলে আগের চেয়ে দ্রুত অন্য সার্ভারে যায়। চেপে ধরলে যে “2×” লেখা আসে সেটা এখন ছোট আর আরও উপরে (Android প্লেয়ারে: নতুন অ্যাপ ভার্সন 0.39)'],
  ['Live TV: when your internet drops for a while, good channels are no longer hidden. The ones hidden by mistake come back by themselves', 'লাইভ টিভি: নেট কিছুক্ষণ চলে গেলে ভালো চ্যানেল আর তালিকা থেকে হারায় না। আগে ভুলে লুকানো চ্যানেলগুলো নিজে থেকেই ফিরে আসবে'],
  ['Live TV: opening full screen no longer closes the app when there are thousands of channels', 'লাইভ টিভি: হাজার হাজার চ্যানেল থাকলে ফুল স্ক্রিন খুললে অ্যাপ আর বন্ধ হয়ে যায় না'],
  ['♥ Favourite channels always stay in your list, also when one doesn’t answer for a while (it is shown dimmed)', '♥ পছন্দের চ্যানেল সবসময় তালিকায় থাকে, কোনোটা কিছুক্ষণ সাড়া না দিলেও (ঝাপসা দেখায়)'],
  ['Phone: a channel the small player can’t show opens in full screen by itself. Want full screen every time? Settings → Customize Home & Live TV → Always open channels in full screen', 'ফোনে: ছোট প্লেয়ারে যে চ্যানেল চলে না সেটা নিজে থেকেই ফুল স্ক্রিনে খোলে। সবসময় ফুল স্ক্রিন চান? Settings → হোম ও লাইভ টিভি সাজান → চ্যানেল সবসময় ফুল স্ক্রিনে খোলো'],
  ['Problems report themselves: if the app crashes, stays black, or a video, button or search doesn’t work, Janala sends a small report so it can be fixed (what happened, device model, the last few steps; never film names, searches, links or passwords). Off switch: Settings → Automatic problem reports', 'সমস্যা হলে জানালা নিজেই জানাবে: অ্যাপ ক্র্যাশ, কালো স্ক্রিন, বা ভিডিও, বোতাম, সার্চ কাজ না করলে ছোট একটা রিপোর্ট যায়, যাতে ঠিক করা যায় (কী হয়েছে, ডিভাইস মডেল, শেষ কয়েকটা ধাপ; মুভির নাম, সার্চ, লিংক বা পাসওয়ার্ড কখনো না)। বন্ধ করা যায়: Settings → সমস্যা হলে নিজে নিজে জানানো'],
  ['Samsung / LG / Android TV: the ❤️ Support popup works fully with the remote (language, ✕, Bank / bKash, Back), and Preview Themes opens right on the themes', 'Samsung / LG / Android টিভি: ❤️ সাপোর্ট পপআপ এখন রিমোটে পুরোপুরি চলে (ভাষা, ✕, ব্যাংক / বিকাশ, Back), আর “থিম প্রিভিউ দেখুন” চাপলে সরাসরি থিমের জায়গায় যায়'],
  ['Live TV in full screen: ⏮ ⏭ go to the previous / next channel, and the Channels button opens your list at the right (the category you came from, ♥ Favourites or All), without leaving the player (Android: new app version 0.36)', 'লাইভ টিভি ফুল স্ক্রিনে: ⏮ ⏭ চাপলে আগের / পরের চ্যানেল, আর “চ্যানেল” বোতামে ডান পাশে তালিকা খোলে (যে ক্যাটাগরি থেকে এসেছেন, ♥ পছন্দের বা সব), প্লেয়ার থেকে বের হতে হয় না (Android-এ নতুন অ্যাপ 0.36)'],
  ['Backup file (Settings, phone and PC): save your history, lists, ♥ channels and settings in one file and restore them on a new device, even when no linked device is left. Works between Janala and Janala Next (saving on Android: new app version 0.36)', 'ফাইলে ব্যাকআপ (Settings, ফোন ও PC): হিস্ট্রি, তালিকা, ♥ চ্যানেল আর সেটিংস এক ফাইলে রাখুন, নতুন ডিভাইসে সেখান থেকে ফিরিয়ে আনুন, লিংক করা কোনো ডিভাইস না থাকলেও। Janala আর Janala Next দুটোতেই একই ফাইল চলে (Android-এ সেভ করতে নতুন অ্যাপ 0.36)'],
  ['Going back from a movie or series lands where you were: the same list (e.g. ♥ Favourites), the same scroll and the same place in the row', 'মুভি বা সিরিজের পাতা থেকে ফিরলে আগের জায়গাতেই থাকবেন: একই তালিকা (যেমন ♥ পছন্দের), একই স্ক্রল, সারিতেও একই জায়গা'],
  ['Live TV on the phone: tapping a channel now plays it small at the top while the list stays; the full-screen button or a second tap opens it big. The list is also much smoother with thousands of channels', 'ফোনে লাইভ টিভি: চ্যানেলে চাপলে এখন আগে উপরে ছোট করে চলে, নিচে তালিকা থাকে; ফুল স্ক্রিন বোতাম বা আরেকবার চাপলে বড় হয়। হাজার হাজার চ্যানেলেও তালিকা এখন অনেক মসৃণ'],
  ['Live TV shows exactly how many channels play on your internet, counting up while the check runs (dimmed = not checked yet). Channels that answer fastest come first', 'আপনার ইন্টারনেটে ঠিক কতটা চ্যানেল চলে লাইভ টিভি এখন সেটাই দেখায়, চেক চলার সাথে সংখ্যা বাড়ে (ঝাপসা = এখনো চেক হয়নি)। যেগুলো সবচেয়ে দ্রুত সাড়া দেয় সেগুলো আগে'],
  ['Privacy: anonymous statistics (device model, app opens, time used by hour) are now on by default, only ever used as totals to improve Janala and in summary reports that may be given or sold to partners such as ISPs; never your name, phone number or what you watch. If you said no before, it stays off. Switch it off any time: Settings → Anonymous statistics. Privacy policy: janalabd.cv/privacy.html', 'গোপনীয়তা: নাম-পরিচয়হীন পরিসংখ্যান (ডিভাইস মডেল, কতবার অ্যাপ খোলা হয়, কতক্ষণ ও কোন ঘণ্টায় চলে) এখন থেকে শুরুতেই চালু থাকবে। শুধু মোট হিসাবে ব্যবহার হয়, জানালা উন্নত করতে আর সারাংশ রিপোর্টে, যা ISP-র মতো পার্টনারদের দেওয়া বা বিক্রি করা হতে পারে; নাম, ফোন নম্বর বা কী দেখেন তা কখনো পাঠানো হয় না। আগে “না” বলে থাকলে বন্ধই থাকবে। যেকোনো সময় বন্ধ করুন: Settings → নাম-পরিচয়হীন পরিসংখ্যান। গোপনীয়তা নীতি: janalabd.cv/privacy.html'],
  ['Live TV, newly organised: Bangladesh, Bangla News and India Bangla each have their own category, then Sports, Kids, Movies and the rest. Every category shows how many channels it has, with Bangla channels and the best picture (4K, Full HD) first', 'লাইভ টিভি নতুন করে সাজানো: বাংলাদেশ, বাংলা খবর আর ভারতীয় বাংলা এখন আলাদা ক্যাটাগরি, তারপর খেলা, কিডস, মুভি আর বাকিগুলো। কোন ক্যাটাগরিতে কতটা চ্যানেল তা পাশেই লেখা, আর বাংলা চ্যানেল ও সবচেয়ে ভালো ছবি (4K, Full HD) আগে'],
  ['Live TV no longer stutters while Janala checks channels: the check waits while you watch. A channel that doesn’t open or keeps stopping moves to the same channel on another server by itself (Android: new app version 0.35)', 'চ্যানেল চেক চলার সময় লাইভ টিভি আর আটকাবে না: দেখার সময় চেক থেমে থাকে। কোনো চ্যানেল না খুললে বা বারবার আটকালে নিজে থেকেই একই চ্যানেলের অন্য সার্ভারে চলে যায় (Android-এ নতুন অ্যাপ 0.35)'],
  ['Opening the app: “Nothing here yet” no longer shows while servers are still being checked', 'অ্যাপ খোলার সময়: সার্ভার চেক চলার মধ্যে আর ভুল করে “এখানে কিছু নেই” দেখায় না'],
  ['Search by actor or director: type a name (e.g. Shah Rukh Khan, Christopher Nolan) to see their movies and series on your servers', 'অভিনেতা বা পরিচালকের নাম দিয়ে খোঁজা: নাম লিখলেই (যেমন Shah Rukh Khan, Christopher Nolan) আপনার সার্ভারে থাকা তাঁর মুভি-সিরিজ দেখাবে'],
  ['Default speed and “Hide CAM prints” in Settings; press and hold the picture for 2× speed, let go to return (holding the subtitles still moves them) (Android: new app version 0.34)', 'Settings-এ ডিফল্ট স্পিড আর “CAM print লুকান”; ভিডিও চলার সময় স্ক্রিন চেপে ধরলে 2× স্পিড, ছাড়লে আগের মতো (সাবটাইটেল চেপে ধরলে আগের মতোই সরানো যায়) (Android-এ নতুন অ্যাপ 0.34)'],
  ['Phone player: all buttons stay on screen; “Fit” and “Next” no longer go off the right edge', 'ফোনের প্লেয়ার: সব বোতাম স্ক্রিনেই থাকে; “Fit” আর “Next” আর ডানে হারিয়ে যায় না'],
  ['Android player: the picture no longer stays black (sound only) after you load your own subtitle file, or after locking the phone or leaving Janala and coming back (new app version 0.33)', 'Android প্লেয়ার: নিজের সাবটাইটেল ফাইল লোড করলে বা ফোন লক করে খুললে বা অন্য অ্যাপ থেকে ফিরে এলে আর ভিডিও কালো হয়ে শুধু শব্দ চলে না (নতুন অ্যাপ ভার্সন 0.33)'],
  ['Linked devices (Settings → Link Devices): watched marks, Live TV ♥ channels, languages and favourite servers will also stay the same on all your devices; a new device copies your Home layout and subtitle look once. Starts by itself in early January. Servers you added yourself are never sent', 'লিংক করা ডিভাইস (Settings → ডিভাইস লিংক): দেখা হয়েছে চিহ্ন, লাইভ টিভির ♥ চ্যানেল, ভাষা আর প্রিয় সার্ভারও আপনার সব ডিভাইসে এক থাকবে; নতুন ডিভাইসে হোমের সাজ আর সাবটাইটেলের চেহারা একবার কপি হবে। জানুয়ারির শুরুতে নিজে থেকেই চালু হবে। নিজে যোগ করা সার্ভার কখনো পাঠানো হয় না'],
  ['Watched: marking an episode by press and hold now stays; before, sync took the mark away a moment later', 'দেখা হয়েছে: পর্ব চেপে ধরে দেওয়া চিহ্ন এখন থাকে; আগে sync চালু থাকলে একটু পরেই উঠে যেত'],
  ['Samsung / LG TV: the top Bank / bKash tabs switch as soon as the remote lands on them; the supporter-code box is always open; ▲ ▼ ✕ in language order are next to the number, so the remote reaches them; a search box never traps the remote (↑ ↓ and RETURN leave it), so RETURN leaves Live TV again and the cursor lands in the menu. Live TV: Full HD and HD channels come first in every category', 'Samsung / LG টিভি: উপরের ব্যাংক / বিকাশ ট্যাবে রিমোট গেলেই বদলে যায়; সাপোর্টার কোডের বক্স সবসময় খোলা; ভাষার ক্রমে ▲ ▼ ✕ নম্বরের পাশে, তাই রিমোট পৌঁছায়; সার্চ বক্স আর রিমোট আটকে রাখে না (↑ ↓ আর RETURN বের করে আনে), ফলে RETURN চাপলে লাইভ টিভি থেকে বের হওয়া যায় আর cursor মেনুতে বসে। লাইভ টিভি: প্রতিটা ক্যাটাগরিতে Full HD আর HD চ্যানেল আগে'],
  ['Samsung / LG TV: the remote now reaches bKash / Bank and every box on the payment form, Customize works after OK, ▲▼ in language order keep their place, Live TV search is reachable, cards no longer stick together on older TVs, and the library-loading box shows real progress and can be hidden. The Bangla live category no longer shows foreign “RTV …” channels', 'Samsung / LG টিভি: রিমোট এখন bKash / ব্যাংক ট্যাব আর পেমেন্ট ফর্মের সব বক্সে যায়, OK চাপার পর Customize কাজ করে, ভাষার ক্রমে ▲▼ চাপলে cursor হারায় না, লাইভ টিভির সার্চে যাওয়া যায়, পুরনো টিভিতে কার্ড আর গায়ে গায়ে লেগে থাকে না, আর লাইব্রেরি লোডিং-এ আসল অগ্রগতি দেখায় ও বন্ধ করা যায়। লাইভ টিভির বাংলা ক্যাটাগরিতে আর বিদেশি “RTV …” চ্যানেল নেই'],
  ['Settings is shorter: favourite servers are now starred only on a title page (☆), and a language in your order can’t be blocked at the same time', 'Settings ছোট হলো: প্রিয় সার্ভার এখন শুধু মুভির পাতায় ☆ দিয়ে, আর ক্রমে রাখা ভাষা একসাথে ব্লক করা যায় না'],
  ['Adding a server: a server that works is no longer refused with “Not reachable from your ISP”; a website with no server Janala can read now says so', 'সার্ভার যোগ: চলা সার্ভারকে আর “আপনার ISP থেকে খোলে না” বলে ফেরানো হয় না; যে সাইটে জানালা পড়তে পারে এমন সার্ভার নেই, সেটা এখন পরিষ্কার বলে দেয়'],
  ['Subtitles: broken letters like “â™ª” or “donâ€™t” are fixed by themselves (♪, don’t); pick the subtitle size and colour in the Subtitles menu. Speed 1.75× added (new app version 0.32)', 'সাবটাইটেল: “â™ª” বা “donâ€™t”-এর মতো ভাঙা অক্ষর নিজে থেকেই ঠিক হয়ে যায় (♪, don’t); সাবটাইটেল মেনুতে মাপ আর রং বেছে নিন। স্পিড 1.75× যোগ হলো (নতুন অ্যাপ ভার্সন 0.32)'],
  ['Watched: an episode counts as watched once you reach the last 3 minutes (the credits) or 92 %, even after skipping through it. Press and hold an episode (TV: hold OK) to mark it watched or not watched', 'দেখা হয়েছে: শেষের ৩ মিনিট (ক্রেডিট) বা ৯২%-এ পৌঁছালেই পর্বটা দেখা হয়েছে ধরা হয়, টেনে টেনে দেখলেও। পর্বে চেপে ধরুন (টিভিতে OK চেপে ধরুন): দেখা হয়েছে চিহ্ন দিন বা তুলুন'],
  ['Chapters + Skip intro in the Android player (phone and Android TV): a video with chapters shows marks on the seek bar and a Chapters button; the current chapter’s name sits next to the time; “Skip recap” / “Skip intro” jump past them, and in the end credits “Next episode” (TV: press OK). PC, Samsung and LG come next (new app version 0.31)', 'অ্যান্ড্রয়েড প্লেয়ারে চ্যাপ্টার + ইন্ট্রো বাদ দিন (ফোন ও Android TV): চ্যাপ্টার থাকা ভিডিওতে সিক বারে দাগ আর “চ্যাপ্টার” বোতাম; সময়ের পাশে চলতি চ্যাপ্টারের নাম; রিক্যাপ / ইন্ট্রো চলার সময় “বাদ দিন” চাপলে পার হয়ে যায়, আর শেষের ক্রেডিটে “পরের পর্ব” (টিভিতে OK)। PC, Samsung আর LG-তে আসছে (নতুন অ্যাপ ভার্সন 0.31)'],
  ['Your languages first: Settings → Audio & subtitle languages — put languages in your order (e.g. English > Japanese > Bangla) and block the ones you never want (e.g. Hindi, Tamil); every player follows it. Star your favourite servers (Settings, or ☆ on a title page): their files come first (new app version 0.30)', 'আপনার ভাষা আগে: Settings → অডিও ও সাবটাইটেলের ভাষা — পছন্দের ক্রমে ভাষা সাজান (যেমন English > Japanese > বাংলা), যেগুলো কখনো চান না ব্লক করুন (যেমন হিন্দি, তামিল); সব প্লেয়ার এটা মানবে। প্রিয় সার্ভারে তারা দিন (Settings বা মুভির পাতায় ☆): তাদের ফাইল আগে আসবে (নতুন অ্যাপ ভার্সন 0.30)'],
  ['Your own subtitle while streaming: in the player open Subtitles → “Load my subtitle file…” and pick a .srt / .ass / .ssa / .vtt from your phone, Android TV or PC; Janala remembers it for that video (new app version 0.29)', 'স্ট্রিমের সময় নিজের সাবটাইটেল: প্লেয়ারে সাবটাইটেল → “নিজের সাবটাইটেল ফাইল লোড করুন…” চেপে ফোন, Android TV বা PC থেকে .srt / .ass / .ssa / .vtt বেছে নিন; ওই ভিডিওর জন্য জানালা মনে রাখবে (নতুন অ্যাপ ভার্সন 0.29)'],
  ['Subtitles: press and hold them, then drag up or down (handy over burned-in text); the spot is remembered. On TV: ▲ / ▼ in the Subtitles menu', 'সাবটাইটেল: চেপে ধরে উপরে-নিচে টেনে সরান (ভিডিওর ভেতরের লেখার উপর পড়লে কাজে লাগে), জায়গা মনে থাকে। টিভিতে: সাবটাইটেল মেনুতে ▲ / ▼'],
  ['Audio and Subtitles now have their own buttons in the player (new app version 0.28)', 'প্লেয়ারে অডিও আর সাবটাইটেলের এখন আলাদা বোতাম (নতুন অ্যাপ ভার্সন 0.28)'],
  ['Picture-in-picture: the small window now keeps the picture size you chose (Fit / Crop / Stretch / 16:9 / 4:3), so nothing looks stretched; and starting another video stops the one in the small window (app version 0.27)', 'ছোট উইন্ডো (PiP): ছোট উইন্ডো এখন প্লেয়ারে বাছাই করা মাপ (Fit / Crop / Stretch / 16:9 / 4:3) মানে, টানা টানা দেখায় না; আর একটা চলার সময় আরেকটা ভিডিও চালালে ছোট উইন্ডোরটা থেমে যায় (নতুন অ্যাপ ভার্সন 0.27)'],
  ['Series: episodes you finished now show a ✓ and “Watched”, half-watched ones show how many minutes are left, and each season shows “3 / 8 episodes watched” with a bar per episode — also when MX Player or VLC played it', 'সিরিজ: শেষ করা পর্বে এখন ✓ আর "দেখা হয়েছে", অর্ধেক দেখা পর্বে কত মিনিট বাকি, আর প্রতিটা সিজনে "৩ / ৮ পর্ব দেখা হয়েছে" সাথে প্রতি পর্বের দাগ — MX Player বা VLC-তে দেখলেও'],
  ['A finished episode or movie starts from the beginning when you play it again', 'শেষ করা পর্ব বা মুভি আবার চালালে এখন শুরু থেকে চলে'],
  ['Share Janala now sends the janalabd.cv link', 'জানালা শেয়ার করলে এখন janalabd.cv লিংক যায়'],
  ['PC app (Windows / Linux / Mac): play in your own player — VLC, PotPlayer, MPC-HC, MPC-BE, KMPlayer, mpv and more are found by themselves (Settings → Play videos with), or pick any program. In Janala’s player, one click continues in that player from the same moment', 'PC অ্যাপ (Windows / Linux / Mac): নিজের পছন্দের প্লেয়ারে চালান — VLC, PotPlayer, MPC-HC, MPC-BE, KMPlayer, mpv ইত্যাদি জানালা নিজেই খুঁজে নেয় (Settings → কোন প্লেয়ারে চলবে), বা যেকোনো প্রোগ্রাম বেছে দিন। জানালার প্লেয়ার থেকেও এক ক্লিকে একই জায়গা থেকে ওই প্লেয়ারে চালানো যায়'],
  ['Old Samsung and LG TVs: the remote scrolls What’s new again, and the search box and Enter work everywhere', 'পুরনো Samsung আর LG TV: রিমোট দিয়ে আবার “নতুন যা এসেছে” স্ক্রল হয়, আর সার্চ বক্স ও Enter সব জায়গায় কাজ করে'],
  ['My videos on Home and in the side menu, and “Open with Janala” when you tap a video in your phone’s files or WhatsApp', 'আমার ভিডিও এখন হোমে আর পাশের মেনুতে, আর ফোনের ফাইল বা WhatsApp-এ ভিডিও ট্যাপ করলে “জানালা দিয়ে খুলুন”'],
  ['Videos shot upright (camera, WhatsApp, reels) play upright and fill the phone screen; the rotate button turns any video', 'খাড়া করে তোলা ভিডিও (ক্যামেরা, WhatsApp, রিলস) খাড়াভাবেই পুরো স্ক্রিনে চলবে; ঘোরানোর বাটন দিয়ে যেকোনো ভিডিও ঘোরাতে পারবেন'],
  ['Customize: a row that is on but still empty now says why it isn’t on Home yet', 'Customize: কোনো সারি চালু কিন্তু খালি থাকলে এখন লেখা থাকে কেন সেটা হোমে নেই'],
  ['My videos: play any video on this phone or PC — movies you downloaded anywhere, camera videos, WhatsApp videos (Settings → My videos)', 'আমার ভিডিও: ফোন বা PC-র যেকোনো ভিডিও চালান — যেখান থেকেই নামানো সিনেমা, ক্যামেরার ভিডিও, WhatsApp-এর ভিডিও (Settings → আমার ভিডিও)'],
  ['Abroad or no BDIX? Janala still plays your own videos', 'বিদেশে আছেন বা BDIX নেই? জানালা তবুও আপনার নিজের ভিডিও চালাবে'],
  ['Add your own subtitle (.srt .ass .vtt) to your videos', 'নিজের ভিডিওতে নিজের সাবটাইটেল (.srt .ass .vtt) যোগ করুন'],
  ['Live TV shows only the channels that play on your internet: Janala quietly checks every channel on your ISP and hides the ones that don’t work (switch in Customize to see all)', 'লাইভ টিভিতে এখন শুধু আপনার ইন্টারনেটে চলা চ্যানেল: জানালা নিজে পেছনে আপনার ISP-তে প্রতিটা চ্যানেল যাচাই করে, যেগুলো চলে না সেগুলো লুকিয়ে ফেলে (Customize থেকে চাইলে সব দেখাতে পারবেন)'],
  ['Customize Home & Live TV: switch Home rows and Live TV categories on / off, and drag rows into your own order (e.g. Korean first) — on TV: OK on ⠿, move with ↑ ↓, OK again', 'হোম ও লাইভ টিভি সাজান: হোমের সারি আর লাইভ টিভির ক্যাটাগরি চালু/বন্ধ করুন, আর টেনে নিজের পছন্দমতো ক্রমে সাজান (যেমন কোরিয়ান সবার আগে) — TV-তে: ⠿ এ OK, ↑ ↓ দিয়ে সরান, আবার OK'],
  ['Release year and IMDb rating on every poster card', 'প্রতিটা পোস্টারে মুক্তির সাল আর IMDb রেটিং'],
  ['Smarter search: finds typos and Bangla names, Movies / Series filter, and never says “not found” too early', 'আরও স্মার্ট সার্চ: বানান ভুল ও বাংলা নামেও খুঁজে পায়, মুভি / সিরিজ ফিল্টার, আর আগেভাগে ভুল করে “পাওয়া যায়নি” দেখায় না'],
  ['Faster Live TV search, calmer focus on TV, and Back on TV returns to the page you came from', 'আরও দ্রুত লাইভ টিভি সার্চ, TV-তে আরও পরিষ্কার ফোকাস, আর TV-তে Back চাপলে যে পাতা থেকে এসেছিলেন সেখানেই ফেরে'],
  ['Smart TV Max Smoothness (Samsung Tizen, LG webOS & Android TV): Home Row Virtualization, background Web Worker search, instant Continue Watching removal (× Remove), lightweight w185 TV posters, and spaced TV Settings grids for effortless remote control', 'Smart TV সর্বোচ্চ স্মুথনেস আপডেট (Samsung, LG ও Android TV): Home রো ভার্চুয়ালাইজেশন, ব্যাকগ্রাউন্ড ওয়েব ওয়ার্কার সার্চ, ইনস্ট্যান্ট Continue Watching রিমুভ (× Remove), হালকা পোস্টার ও গোছানো সেটিংস গ্রিড — টিভি রিমোটে এখন একদম মাখনের মতো চলবে'],
  ['Soft Background Theme Music with smart idle auto-pause & Low/Medium/High volume: enjoy relaxing jazz piano while browsing — auto-pauses during movies, trailers, Live TV, or after 2.5 min idle (1-tap mute in sidebar/mobile & volume in Settings)', 'হালকা ব্যাকগ্রাউন্ড থিম মিউজিক (স্মার্ট অটো-পজ ও Low/Medium/High সাউন্ড): ব্রাউজ করার সময় মিষ্টি জ্যাজ পিয়ানো বাজবে — মুভি, ট্রেইলার, লাইভ টিভি চালালে বা ২.৫ মিনিট অলস থাকলে অটো থেমে যাবে (১-ট্যাপ মিউট ও Settings-এ সাউন্ড কন্ট্রোল)'],
  ['Sleek dark theme-aware UI polish: clean slim dark scrollbars matching every Janala theme across web, PC & mobile (and completely hidden on Smart TVs)', 'ডার্ক থিম-ম্যাচিং UI পোলিশ: ওয়েব, পিসি ও মোবাইলে জানালার থিমের সাথে মিল রেখে স্লিম ডার্ক স্ক্রলবার যুক্ত করা হয়েছে (স্মার্ট টিভিতে সম্পূর্ণ ক্লিন থাকবে)'],
  ['Live TV ♥ Favourites tab: tap the ♥ icon on any channel (or Favourite in the TV overlay) to save it — open the new ♥ Favourites tab to watch only your chosen channels', 'লাইভ টিভিতে ♥ পছন্দের (Favourites) ট্যাব: যেকোনো চ্যানেলে ♥ ট্যাপ করে (বা TV ওভারলে থেকে) সেভ করুন — নতুন ♥ পছন্দের ট্যাব থেকে শুধু আপনার বাছাই করা চ্যানেলগুলোই দেখুন'],
  ['Remove from Continue Watching (×) + Watch Trailer button: clear finished or unwanted titles in 1 tap (synced across devices) and watch official trailers right inside any movie or series page', 'Continue Watching থেকে রিমুভ (×) ও Watch Trailer বাটন: ১ ট্যাপেই Continue Watching থেকে যেকোনো মুভি সরান (সব ডিভাইসে সিংক হবে) এবং মুভি/সিরিজ পেজেই অফিসিয়াল ট্রেইলার দেখুন'],
  ['Smart TV Library Size selector (Fast / More / Full): TV users can now pick Fast (800), More (2,500), or Full (All movies) in Settings with estimated load time', 'স্মার্ট টিভিতে লাইব্রেরি সাইজ অপশন (Fast / More / Full): টিভি ইউজাররা এখন Settings থেকে ফাস্ট (৮০০), মিডিয়াম (২,৫০০) বা ফুল (সব মুভি) পছন্দমতো বেছে নিতে পারবেন'],
  ['Smoother movie & series scrolling: optimized poster grid rendering for faster scrolling across phones, PCs and TVs', 'আরও স্মুথ মুভি ও সিরিজ স্ক্রলিং: ফোন, পিসি ও টিভিতে দ্রুত ও ল্যাগ-ফ্রি স্ক্রলিংয়ের জন্য পোস্টার গ্রিড অপ্টিমাইজ করা হয়েছে'],
  ['Cleaner Live TV & verified Sports channels: duplicate channels (like "18.Independent TV" / "Independent") now merge into one card, dead/off-air channels hide automatically for your ISP, and Sports "See all" highlights active working channels in green', 'আরও পরিষ্কার লাইভ টিভি ও চালু স্পোর্টস চ্যানেল: ডুপ্লিকেট চ্যানেল (যেমন "18.Independent TV" / "Independent") এখন একটি কার্ডে দেখাবে, আপনার ISP-তে বন্ধ থাকা চ্যানেল অটো হাইড হবে, আর স্পোর্টস "সব দেখুন"-এ চালু চ্যানেল সবুজ রঙে দেখাবে'],
  ['Live TV soundbar & controls now auto-hide: move your mouse or tap the video to show volume & fullscreen controls — they disappear cleanly after 3 seconds so scores and video are never blocked', 'লাইভ টিভির সাউন্ডবার ও কন্ট্রোল এখন অটো-হাইড হবে: ভিডিওতে মাউস নিলে বা টাচ করলে ভলিউম ও ফুলস্ক্রিন আইকন দেখাবে এবং ৩ সেকেন্ড পর নিজেই হাইড হয়ে যাবে — স্কোরবোর্ড আর ঢাকা পড়বে না'],
  ['Cross-Device QR Sync (No Login, 100% Free): open Settings → Link Devices to pair Web, Android, LG/Samsung TV & Janala Next (PC/Tablet) — Continue Watching, exact resume time & Watchlist stay synced automatically', 'ক্রস-ডিভাইস QR সিংক (লগইন ছাড়াই, ১০০% ফ্রি): Settings → ডিভাইস লিংক থেকে Web, Android, LG/Samsung TV আর Janala Next (PC/ট্যাবলেট) পেয়ার করুন — Continue Watching, ঠিক যেখানে থেমেছিলেন আর Watchlist অটোমেটিক সিংক থাকবে'],
  ['Voluntary Support Janala & Themes: all core features stay 100% free forever — voluntary supporters unlock the Supporter badge & 5 extra themes (OLED Black, BD Emerald, Royal Gold, Midnight Blue, AMOLED Violet) across every linked device', 'স্বেচ্ছায় সাপোর্ট ও এক্সট্রা থিম: সব ফিচার সবসময় ১০০% ফ্রি — স্বেচ্ছায় সাপোর্ট করলে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আপনার সব পেয়ার্ড ডিভাইসে আনলক হবে'],
  ['Full compatibility for older Smart TVs & browsers (including LG webOS 3.x / Chromium 38, Samsung Tizen & older Android WebViews) + animated Bangla error screen if anything fails to load', 'পুরোনো স্মার্ট টিভি ও যেকোনো ব্রাউজারে (LG webOS 3.x / Chromium 38, Samsung Tizen ও পুরোনো Android WebView) পূর্ণ সাপোর্ট + কোনো কারণে লোড না হলে সুন্দর অ্যানিমেটেড বাংলা এরর স্ক্রিন'],
  ['Live TV redesigned on Android: categories first, fastest working channels on top, instant native VLC playback on tap, cleaner notifications & fixed team badges', 'Android-এ লাইভ টিভি আরও গোছানো: ক্যাটাগরি সবার আগে, ফাস্ট ওয়ার্কিং চ্যানেল ওপরে, ট্যাপ করলেই নেটিভ VLC প্লেয়ার, ক্লিন টোস্ট ও টিম ব্যাজ ফিক্স'],
  ['Live Matches Now row on Home: whenever a Football or Cricket match is live (and a working sports channel is active on your internet), jump straight into the game in one tap', 'Home পেজে "এখন লাইভ খেলা": ফুটবল বা ক্রিকেট ম্যাচ লাইভ চললে (এবং আপনার ইন্টারনেটে স্পোর্টস চ্যানেল চালু থাকলে) এক ট্যাপেই সরাসরি খেলায় ঢুকে যান'],
  ['Live Cricket scores & schedule added alongside Football in Live TV — switch between Football & Cricket, tap Watch Live or set kickoff notifications', 'লাইভ টিভিতে ফুটবলের সাথে এখন লাইভ ক্রিকেট স্কোর ও শিডিউল — ফুটবল ও ক্রিকেট ট্যাবে সুইচ করে Watch Live বা নোটিফিকেশন সেট করুন'],
  ['Real kickoff notifications for Football matches on Android (works even when the app is closed) + switch What\'s new between English & বাংলা', 'Android-এ ফুটবল ম্যাচের আসল নোটিফিকেশন (অ্যাপ বন্ধ থাকলেও খেলা শুরুর ৫ মিনিট আগে জানাবে) + আপডেট পপআপে English ও বাংলা সুইচ'],
  ['Full Football schedule page (Live TV → See all): filter by league, see BD kickoff times, Watch Live in one tap, or save match reminders', 'পূর্ণাঙ্গ ফুটবল শিডিউল পেজ (লাইভ টিভি → সব দেখুন): লিগ অনুযায়ী ফিল্টার, বাংলাদেশ সময়ে খেলার সূচি, এক ট্যাপে Watch Live আর রিমাইন্ডার সেভ'],
  ['Live Football scores in Live TV: see live match scores at the top and tap any match to jump straight into a matching sports channel', 'লাইভ টিভিতে ফুটবল লাইভ স্কোর: উপরে এখন চলা ম্যাচের স্কোর দেখুন, আর যেকোনো ম্যাচে ক্লিক করলেই সংশ্লিষ্ট স্পোর্টস চ্যানেলে খেলা চালু হবে'],
  ['Much faster Live TV & IPTV: IPTV channels now scan first before movies, fall back to native playback on CORS blocks, and offer 1-tap VLC playback on Android', 'আরও দ্রুত লাইভ টিভি ও IPTV: মুভি স্ক্যানের আগেই এখন IPTV লোড হবে, CORS ব্লকে নেটিভ প্লেব্যাক ফ্যালব্যাক কাজ করবে এবং Android-এ এক ট্যাপে VLC প্লেয়ার অপশন থাকবে'],
  ['Faster, lighter server updates: uses the static server snapshot with small daily updates so servers stay reliable even at peak hours', 'আরও দ্রুত ও হালকা সার্ভার আপডেট: স্ট্যাটিক স্ন্যাপশট ও দৈনিক ছোট আপডেটের ফলে ব্যস্ত সময়েও সার্ভার তালিকা নির্বিঘ্নে লোড হবে'],
  ['Best print plays first: movies and episodes now pick 4K → 1080p → 720p → SD automatically, keeping CAM prints last (fastest server wins on a tie)', 'সেরা প্রিন্ট আগে চলবে: মুভি ও এপিসোডে এখন 4K → 1080p → 720p → SD আগে প্লে হবে, CAM প্রিন্ট সবার শেষে থাকবে (একই কোয়ালিটিতে ফাস্ট সার্ভার আগে)'],
  ['Picture-in-Picture on Android phones: tap the PiP button or press Home while watching to keep the video playing in a floating mini window', 'Android ফোনে Picture-in-Picture: দেখার সময় PiP বাটন বা Home চাপলে ছোট ভাসমান উইন্ডোতে ভিডিও চলতেই থাকবে'],
  ['Screen lock in the Android phone player: tap the lock icon to block stray touches while watching', 'Android ফোনের প্লেয়ারে স্ক্রিন লক: লক বাটন চাপলে ভুলে টাচ লাগলেও ভিডিও থামবে না'],
  ['Picture size modes like MX / VLC (Fit, Crop, Stretch, 16:9, 4:3, 100%) — your choice is remembered', 'MX / VLC-র মতো ছবির মাপ (Fit, Crop, Stretch, 16:9, 4:3, 100%) — আপনার পছন্দ মনে রাখা হয়'],
  ['Quick reactions (👍 ❤️ 😐 👎) on announcement popups so you can share feedback in one tap', 'ঘোষণার পপআপে এক ট্যাপে প্রতিক্রিয়া (👍 ❤️ 😐 👎) জানানোর সুবিধা'],
  ['New player, the same as Janala Next: quality, audio & subtitles at the top, round ±10 / play buttons, one clean seek bar (install the new APK once)', 'নতুন প্লেয়ার, হুবহু Janala Next-এর মতো: উপরে কোয়ালিটি, অডিও ও সাবটাইটেল, গোল ±১০ / প্লে বাটন, নিচে একটাই পরিষ্কার সিক বার (একবার নতুন APK বসাতে হবে)'],
  ['New Quality button in the player — switch 4K / 1080p / 720p while watching, it carries on from the same moment', 'প্লেয়ারে নতুন কোয়ালিটি বাটন — দেখতে দেখতেই 4K / 1080p / 720p বদলান, যেখানে ছিলেন সেখান থেকেই চলবে'],
  ['New "My List" — Watch later and Favourites in one place (in the menu on TV, at the top of Home on phones)', 'নতুন "আমার তালিকা" — Watch later আর Favourite এক জায়গায় (টিভিতে মেনুতে, ফোনে Home-এর উপরে)'],
  ['Live TV redesigned: categories open as you move onto them, every channel the same size, LIVE on the one playing', 'লাইভ টিভি নতুন করে সাজানো: ক্যাটাগরিতে গেলেই খোলে, সব চ্যানেল সমান মাপে, যেটা চলছে তাতে LIVE লেখা'],
  ['TV remote moves one card at a time, with a red border on the selected card — categories and years match', 'টিভিতে রিমোট একবারে একটা করে কার্ডে যায়, বাছাই করা কার্ডে লাল বর্ডার — ক্যাটাগরি আর সালেও একই রং'],
  ['Proper space between the poster and the text on movie pages (old Samsung TVs too)', 'মুভির পেজে লেখা আর পোস্টারের মাঝে সুন্দর ফাঁকা জায়গা (পুরনো Samsung টিভিতেও)'],
  ['The menu and remote never get stuck — the menu stays put on Live TV', 'মেনু আর রিমোট কখনো আটকে যাবে না — লাইভ টিভিতে মেনু নিজে নড়বে না'],
  ["Samsung TVs play movies and live TV in the TV's own player — MKV and HEVC just work", 'Samsung টিভিতে মুভি ও লাইভ টিভি টিভির নিজস্ব প্লেয়ারে — MKV, HEVC আটকাবে না'],
  ['Servers are found once and saved for your internet (ISP) — no scanning every time', 'সার্ভার একবার খুঁজে আপনার ইন্টারনেটের (ISP) নামে সেভ থাকে — বারবার স্ক্যান নেই'],
];

export function WhatsNew({ hidden }: { hidden?: boolean }) {
  const [open, setOpen] = useState(false);
  const [more, setMore] = useState(false);
  const [cardLang, setCardLang] = useState<'en' | 'bn'>('en');
  const [slideDir, setSlideDir] = useState<'l' | 'r' | ''>('');
  useEffect(() => {
    const show = () => (setMore(false), setCardLang('en'), setSlideDir(''), setOpen(true));
    window.addEventListener('janala:whats-new', show);
    return () => window.removeEventListener('janala:whats-new', show);
  }, []);
  useEffect(() => {
    let seen = '';
    try {
      seen = localStorage.getItem(SEEN) ?? '';
    } catch {
      /* no storage */
    }
    if (seen === NEWS_ID) return;
    // a brand-new install has nothing "new" to read about: just remember this version
    if (!settings.get().onboarded) {
      close();
      return;
    }
    const id = window.setTimeout(() => setOpen(true), 2500); // after the intro, once the home screen is up
    return () => clearTimeout(id);
  }, []);
  useEffect(() => {
    if (!open) return;
    // the remote's cursor goes onto "ঠিক আছে" even if it was in the side menu (Android TV / Samsung)
    const before = getCurrentFocusKey();
    const grab = () => {
      try {
        setFocus('NEWS_OK');
      } catch {
        /* not mounted yet */
      }
    };
    const t1 = window.setTimeout(grab, 30);
    const t2 = window.setTimeout(grab, 400);
    const freeBack = guardBack(() => (close(), true));
    return () => {
      clearTimeout(t1);
      clearTimeout(t2);
      freeBack();
      // closed: the cursor goes back where it was (or onto the page), never left on a vanished button
      window.setTimeout(() => {
        try {
          setFocus(before && before !== 'NEWS_OK' ? before : ROOT_FOCUS_KEY);
        } catch {
          /* ignore */
        }
        // nothing focused before (or it's gone): the side menu, on the page you are on
        if (!document.querySelector('.is-focused'))
          try {
            setFocus(isTV() ? 'NAV' : ROOT_FOCUS_KEY);
          } catch {
            /* ignore */
          }
      }, 30);
    };
  }, [open]);
  // TV remote: ▲ ▼ scroll the list first (the middle points can be read), and only at its top / bottom move to the
  // buttons; ◀ ▶ switch English / বাংলা. Capture phase, before the spatial navigation sees the key.
  const listRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open || !isTV()) return;
    const onKey = (e: KeyboardEvent) => {
      const el = listRef.current;
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        if (!el) return;
        const down = e.key === 'ArrowDown';
        const room = down ? el.scrollHeight - el.clientHeight - el.scrollTop : el.scrollTop;
        if (room > 4) {
          el.scrollBy({ top: (down ? 1 : -1) * Math.max(80, el.clientHeight * 0.4), behavior: 'smooth' });
          e.preventDefault();
          e.stopPropagation();
        }
      } else if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
        setCardLang(e.key === 'ArrowRight' ? 'bn' : 'en');
        e.preventDefault();
        e.stopPropagation();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [open]);
  function close() {
    setOpen(false);
    try {
      localStorage.setItem(SEEN, NEWS_ID);
    } catch {
      /* no storage */
    }
  }
  if (!open || hidden) return null;
  const tv = isTV();
  const bn = cardLang === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const pickLang = (next: 'en' | 'bn') => {
    if (next === cardLang) return;
    setSlideDir(next === 'bn' ? 'l' : 'r');
    setCardLang(next);
  };
  const fontStyle = { fontFamily: bn ? "'Hind Siliguri', 'Inter', system-ui, sans-serif" : "'Inter', system-ui, sans-serif" };
  return (
    <div className="jl-news-bg fixed inset-0 z-[95] grid place-items-center bg-black/80 p-3 sm:p-4" onClick={close}>
      <Zone trap className="jl-news jl-modal jl-modal-in relative flex max-h-[86vh] w-full max-w-2xl flex-col overflow-hidden rounded-3xl bg-[#121218] shadow-2xl ring-1 ring-amber-400/25">
        <div className="flex min-h-0 flex-1 flex-col" style={fontStyle} onClick={(e) => e.stopPropagation()}>
          {/* brand animated flowing gradient ribbon + soft ambient glow */}
          <div className="jl-grad-ribbon shrink-0" />
          <div className="pointer-events-none absolute -top-24 left-1/2 h-44 w-[24rem] -translate-x-1/2 rounded-full bg-brand/15 blur-3xl" />
          {/* Pinned header: always visible at top, never scrolls away */}
          <div className="relative shrink-0 border-b border-white/[0.08] px-5 pb-3.5 pt-4 sm:px-7">
            <div className="flex items-center justify-between gap-2">
              <span className="text-[11px] font-bold uppercase tracking-[0.18em] text-amber-400/90">{L('New update', 'নতুন আপডেট')}</span>
              <div className="inline-flex shrink-0 rounded-full bg-white/[0.08] p-0.5 text-[11px] font-bold ring-1 ring-white/10">
                <button type="button" onClick={() => pickLang('en')} className={`rounded-full px-3 py-1 transition-all duration-200 ${!bn ? 'bg-white text-zinc-950 shadow-sm' : 'text-zinc-300 hover:text-white'}`}>EN</button>
                <button type="button" onClick={() => pickLang('bn')} className={`rounded-full px-3 py-1 transition-all duration-200 ${bn ? 'bg-white text-zinc-950 shadow-sm' : 'text-zinc-300 hover:text-white'}`}>বাংলা</button>
              </div>
            </div>
            <div className="mt-2.5 flex items-center gap-3">
              <div className="jl-news-icon grid h-10 w-10 shrink-0 place-items-center rounded-xl bg-gradient-to-br from-brand to-amber-400 text-white shadow-md shadow-brand/25">
                <Sparkles className="h-5 w-5" />
              </div>
              <div className="min-w-0">
                <h2 className="truncate text-lg font-extrabold tracking-tight text-zinc-100 sm:text-xl">{L("What's new in Janala", 'জানালায় নতুন যা এসেছে')}</h2>
                <p className="text-xs text-zinc-400">{L('Made from your feedback', 'আপনাদের মতামত থেকেই এই আপডেট')} ❤️</p>
              </div>
            </div>
          </div>
          {/* Scrollable middle list: always starts at top (OK button sits outside) */}
          <div ref={listRef} className="relative min-h-0 flex-1 overflow-y-auto px-5 py-3.5 sm:px-7">
            <div className="overflow-hidden">
              <ul key={cardLang} className={`space-y-1.5 ${slideDir === 'l' ? 'jl-slide-l' : slideDir === 'r' ? 'jl-slide-r' : ''}`}>
                {(more ? POINTS : POINTS.slice(0, FIRST)).map(([en, b], i) => (
                  <li key={en} className={`jl-news-li flex gap-3 rounded-xl px-3 py-2 text-[13.5px] text-zinc-200 odd:bg-white/[0.03] ${bn ? 'leading-[1.6]' : 'leading-[1.5]'}`} style={slideDir ? undefined : { animationDelay: `${180 + i * 65}ms` }}>
                    <span className="mt-[0.45rem] h-1.5 w-1.5 shrink-0 rounded-full bg-gradient-to-br from-brand to-amber-400" />
                    <span>{L(en, b)}</span>
                  </li>
                ))}
              </ul>
            </div>
            {!more && POINTS.length > FIRST && (
              <Button variant="ghost" onPress={() => (setMore(true), setTimeout(() => setFocus('NEWS_OK'), 30))} className="mt-1 !px-3 !py-1.5 text-sm font-semibold text-amber-400">
                {L(`See ${POINTS.length - FIRST} more`, `আরও ${String(POINTS.length - FIRST).replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[+d])}টা দেখুন`)} ▾
              </Button>
            )}
            <div className="mt-3">
              {/* Telegram: on a phone the whole box opens the group (one tap, no extra button);
                  on a TV it can't open, so the QR is scanned with a phone */}
              {(() => {
                const inner = (
                  <>
                    <img src="telegram-qr.png" alt="Telegram QR" width={tv ? 88 : 76} height={tv ? 88 : 76} className="shrink-0 rounded-xl bg-white p-1.5 shadow-lg" />
                    <div className="ml-4 min-w-0 text-left">
                      <div className="font-bold leading-snug text-white">{L('Problem? Tell us on Telegram', 'কোনো সমস্যা হলে Telegram-এ জানান')}</div>
                      {tv ? (
                        <p className="mt-1 text-sm text-white/60">{L("Scan the QR code with your phone's camera", 'ফোনের ক্যামেরা দিয়ে QR কোডটা স্ক্যান করুন')}</p>
                      ) : (
                        <span className="mt-2 inline-flex items-center rounded-full bg-sky-500/20 px-3 py-1.5 text-sm font-semibold text-sky-300">
                          <Send className="mr-1.5 h-3.5 w-3.5" />
                          {L('Open group', 'গ্রুপে যান')}
                        </span>
                      )}
                    </div>
                  </>
                );
                const cls = 'jl-news-li flex w-full min-w-0 items-center rounded-2xl border border-sky-400/25 bg-gradient-to-r from-sky-500/15 to-sky-500/5 p-3';
                const style = { animationDelay: `${300 + POINTS.length * 90}ms` };
                return tv ? (
                  <div className={cls} style={style}>
                    {inner}
                  </div>
                ) : (
                  <button type="button" className={cls + ' transition active:scale-[0.98]'} style={style} onClick={() => (openUrl(TELEGRAM), close())}>
                    {inner}
                  </button>
                );
              })()}
            </div>
          </div>
          {/* Pinned footer: OK always visible at bottom */}
          <div className="shrink-0 border-t border-white/[0.08] px-5 py-3.5 sm:px-7">
            <div className="flex justify-center">
              <Button autoFocus focusKey="NEWS_OK" variant="danger" onPress={close} className={(tv ? 'min-w-[12rem] px-10' : 'w-full') + ' justify-center text-sm font-bold'}>
                {L('OK', 'ঠিক আছে')}
              </Button>
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}
