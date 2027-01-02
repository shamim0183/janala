/**
 * Every fixed word of the app, in Bangla (`bn`) and English (`en`). Use: t('play').
 * লেখা বদলাতে শুধু উদ্ধৃতি চিহ্নের ভেতরটা বদলান। নতুন শব্দ bn আর en দুই জায়গাতেই একই নামে দিন।
 */
import { useSyncExternalStore } from 'react';
import { settings } from './settings';

const bn = {
  home: 'হোম', movies: 'মুভি', series: 'সিরিজ', live: 'লাইভ টিভি', myList: 'আমার তালিকা', myVideos: 'আমার ভিডিও', search: 'খুঁজুন', servers: 'সার্ভার', settings: 'সেটিংস',
  play: 'দেখুন', resume: 'চালিয়ে যান', moreInfo: 'বিস্তারিত', back: 'ফিরে যান', seeAll: 'সব দেখুন',
  searchPh: 'মুভি, সিরিজ, চ্যানেল বা অভিনেতার নাম লিখুন বা বলুন…', speak: 'বলুন…', listening: 'শুনছি… এখন বলুন', noResults: 'কিছু পাওয়া যায়নি',
  addServer: 'সার্ভার যোগ করুন', addServerHint: 'সার্ভারের লিংক লিখুন (যেমন 172.16.50.4)', add: 'যোগ করুন', checking: 'পরীক্ষা করা হচ্ছে…',
  scanQr: 'QR স্ক্যান', usePhone: 'ফোন দিয়ে যোগ করুন', pairFailed: 'এখন ফোন-সংযোগ চালু করা গেল না, ইন্টারনেট দেখে আবার চেষ্টা করুন', usePhoneHint: 'ফোনের ক্যামেরা দিয়ে এই QR স্ক্যান করুন, তারপর লিংক দিন',
  working: 'চলছে', addToStremio: 'Stremio-তে যোগ করুন', copyLink: 'লিংক কপি', copied: 'লিংক কপি হয়েছে', stremioLocal: 'এই PC-র পুরো লাইব্রেরি', stremioLocalSub: 'এই PC-তে Stremio থাকলে জানালার সব মুভি-সিরিজ সেখানে দেখা যাবে (জানালা চালু থাকতে হবে)।', stremioOnline: 'অনলাইন (যেকোনো ডিভাইস)', stremioOnlineSub: 'ফোন, TV বা যেকোনো Stremio-তে — আপনার ISP-র নতুন মুভি ও সিরিজ, জানালা ব্যবহারকারীরা শেয়ার করেন। BDIX লিংক, তাই একই ISP-তে চলে।', bgTrailer: 'ব্যাকগ্রাউন্ডে ট্রেলার', bgTrailerSub: 'ব্যানার আর মুভির পাতায় ট্রেলার / ক্লিপ নিঃশব্দে চলবে (ইন্টারনেট ডাটা বাঁচাতে বন্ধ করুন)', subtitleSetting: 'সাবটাইটেল', subtitleSettingSub: 'ভিডিও শুরু হলে এই ভাষার সাবটাইটেল নিজে চালু হবে (না থাকলে ইংরেজি)। প্লেয়ারে যেকোনো সময় বদলাতে পারবেন।', autoUpdates: 'নিজে নিজে আপডেট হয়', newAppVersion: 'জানালার নতুন ভার্সন এসেছে — একবার নামিয়ে নিন', updateReady: 'জানালা আপডেট হয়েছে ✨', download: 'নামান', reloadNow: 'এখনই দেখুন', appVersion: 'ভার্সন', nativePlayer: 'জানালা প্লেয়ার (সব ফরম্যাট, অডিও ও সাবটাইটেল বদল)', director: 'পরিচালক', cast: 'অভিনয়ে', qrNotFound: 'ছবিতে QR কোড পাওয়া যায়নি, আবার চেষ্টা করুন', qrPhotoHint: 'সার্ভারের QR কোডের একটা ছবি তুলুন', qrTakePhoto: 'ছবি তুলুন', newServersFound: 'টি নতুন সার্ভার পাওয়া গেছে', discovering: 'BDIX সার্ভার খোঁজা হচ্ছে', foundSoFar: 'টি পাওয়া গেছে', findAgain: 'সব সার্ভার আবার খুঁজুন', networkChanged: 'নতুন ইন্টারনেট: {isp} — এই নেটওয়ার্কের সার্ভার দেখানো হচ্ছে', serversUpdating: 'সার্ভারের তালিকা আপডেট হচ্ছে, নতুন সার্ভার যোগ হবে (৬ ঘণ্টায় সর্বোচ্চ একবার)। দেখা চালিয়ে যেতে পারেন।', addMore: 'নিজের জানা সার্ভার থাকলে যোগ করুন (না দিলেও চলবে)', notReachable: 'আপনার ISP থেকে খোলে না', notSupported: 'সাইটটা খোলে, কিন্তু এর ভেতরে জানালা পড়তে পারে এমন কোনো মুভি সার্ভার পাওয়া যায়নি। FTP/মুভি সার্ভারের সরাসরি লিংক দিন, বা লিংকটা Telegram-এ পাঠান — আমরা যোগ করে দেব।', items: 'টি', rescan: 'আবার স্ক্যান', remove: 'মুছুন',
  welcome: 'জানালা-য় স্বাগতম', welcomeSub: 'আপনার ISP-র সব FTP আর লাইভ টিভি — এক জায়গায়, বিনামূল্যে।',
  findingServers: 'আপনার ইন্টারনেটে কোন কোন সার্ভার চলে খুঁজছি…', found: 'পাওয়া গেছে', start: 'শুরু করুন', skip: 'পরে করব',
  chooseServer: 'সার্ভার ও কোয়ালিটি', favServerAdd: 'এই সার্ভার প্রিয় করুন', favServerOn: 'প্রিয় সার্ভার (এর ফাইল আগে)', episodes: 'পর্ব', episode: 'পর্ব', watched: 'দেখা হয়েছে', markedWatched: 'দেখা হয়েছে চিহ্ন দেওয়া হলো ✓', subSize: 'সাবটাইটেলের মাপ', subBigger: 'বড়', subSmaller: 'ছোট', subColor: 'সাবটাইটেলের রং', markedUnwatched: 'দেখা হয়নি করে দেওয়া হলো', holdToMark: 'চেপে ধরুন: দেখা হয়েছে চিহ্ন দিন / তুলুন', episodesWatched: 'পর্ব দেখা হয়েছে', seasonDone: 'এই সিজন পুরো দেখা হয়েছে ✓', minLeft: 'মিনিট বাকি', upNext: 'পরের পর্ব', season: 'সিজন', openExternal: 'VLC / MX Player-এ খুলুন',
  playError: 'এই ভিডিও এখানে চলছে না', tryNext: 'অন্য সার্ভারে চেষ্টা', openSite: 'ওয়েবসাইটে খুলুন', subAudio: 'সাবটাইটেল / অডিও', subtitle: 'সাবটাইটেল', audio: 'অডিও', off: 'বন্ধ', loadSubtitle: 'নিজের সাবটাইটেল ফাইল যোগ (.srt .ass .ssa .vtt)', subOn: 'সাবটাইটেল চালু:', pickSubFile: '.srt, .ass, .ssa বা .vtt ফাইল বেছে নিন', tracksHint: 'MKV ফাইলের ভেতরের অডিও/সাবটাইটেল ব্রাউজার বদলাতে দেয় না — Android অ্যাপের জানালা প্লেয়ারে বা VLC-তে সব পাবেন', close: 'বন্ধ করুন',
  emptyTitle: 'এখনও কিছু নেই', emptySub: 'একটা সার্ভার যোগ করুন — বাকি সব অটোমেটিক হবে।',
  scanning: 'নতুন মুভি খোঁজা হচ্ছে', language: 'ভাষা', share: 'আমার যোগ করা সার্ভার সবার সাথে শেয়ার করুন',
  shareSub: 'শুধু সার্ভারের ঠিকানা যায় — পাসওয়ার্ড/সেশন কখনো না। IPTV লিস্ট হলে আগে জিজ্ঞেস করা হয়।',
  shareListAsk: 'এই IPTV লিস্ট সবার সাথে শেয়ার করবেন?', shareListSub: 'কেনা বা নিজের ব্যক্তিগত লিংক হলে শেয়ার করবেন না।', shareListNo: 'না, শুধু আমার জন্য', shareListYes: 'হ্যাঁ, শেয়ার করুন', hub: 'হাব (PC) ঠিকানা', introSound: 'শুরুর সাউন্ড', introSoundSub: 'অ্যাপ খোলার সময় জানালা খোলার শব্দ', extPlayer: 'সবসময় বাইরের প্লেয়ারে চালান',
  about: 'সম্পর্কে', disclaimer: 'জানালা নিজে কোনো ভিডিও রাখে না; এটি শুধু আপনার ISP-র সার্ভারগুলো সুন্দরভাবে দেখায়।',
  allChannels: 'সব', tvVoiceHint: 'রিমোটের 🎤 চেপে ধরে নাম বলুন — বা কীবোর্ডে লিখুন', searchPhTv: 'মুভি, সিরিজ, চ্যানেল বা অভিনেতার নাম…', liveHintTv: 'চ্যানেল বদলান · ↑ ↓ ধরন · OK চালু · RETURN লুকান', oneAudio: 'এই ভিডিওতে বাছাই করার মতো আর কোনো অডিও পাওয়া যায়নি।', quality: 'কোয়ালিটি', oneQuality: 'এই ভিডিওর আর কোনো কোয়ালিটি সার্ভারে নেই।', voiceUnavailable: 'এই ডিভাইসে ভয়েস সার্চ চলছে না — নাম টাইপ করে খুঁজুন।', tapSound: 'শব্দ চালু করতে চাপুন', liveFit: 'পুরো ছবি', liveFill: 'স্ক্রিন ভরান', offAir: 'এই চ্যানেলটি এখন বন্ধ আছে। অন্য চ্যানেল দেখুন।', needApp: 'এই ওয়েবসাইট থেকে সরাসরি BDIX সার্ভার খোলা যায় না', needAppSub: 'Android/TV অ্যাপ ইনস্টল করুন অথবা PC-তে Janala Hub চালান।',
  added: 'যোগ হয়েছে', partnerFound: 'টি পার্টনার সার্ভারও পাওয়া গেছে', newBadge: 'নতুন', serversOnline: 'টি সার্ভার চালু', checkingIps: 'সার্ভার IP চেক হচ্ছে…',
  subPos: 'সাবটাইটেলের জায়গা', subHigher: 'উপরে', subLower: 'নিচে', subBottom: 'নিচে (স্বাভাবিক)', subReset: 'আগের মতো', subDragHint: 'অথবা ছবিতে সাবটাইটেল চেপে ধরে টানুন', subDragNow: 'সাবটাইটেল উপরে-নিচে টানুন', subSaved: 'সাবটাইটেলের জায়গা মনে রাখা হলো',
};
type Dict = typeof bn;
const en: Dict = {
  home: 'Home', movies: 'Movies', series: 'Series', live: 'Live TV', myList: 'My List', myVideos: 'My videos', search: 'Search', servers: 'Servers', settings: 'Settings',
  play: 'Play', resume: 'Resume', moreInfo: 'More info', back: 'Back', seeAll: 'See all',
  searchPh: 'Type or say a movie, series, channel or actor…', speak: 'Speak…', listening: 'Listening… speak now', noResults: 'Nothing found',
  addServer: 'Add server', addServerHint: 'Server link (e.g. 172.16.50.4)', add: 'Add', checking: 'Checking…',
  scanQr: 'Scan QR', usePhone: 'Add with phone', pairFailed: "Couldn't start phone pairing. Check internet and try again", usePhoneHint: 'Scan this QR with your phone camera, then paste the link',
  working: 'Online', addToStremio: 'Add to Stremio', copyLink: 'Copy link', copied: 'Link copied', stremioLocal: "This PC's full library", stremioLocalSub: 'If Stremio is on this PC, every Janala movie & series shows up there (keep Janala running).', stremioOnline: 'Online (any device)', stremioOnlineSub: "Phone, TV or any Stremio — your ISP's newest movies & series, shared by Janala users. BDIX links, so they play on the same ISP.", bgTrailer: 'Trailers in the background', bgTrailerSub: 'Silent trailers / clips behind the banner and title pages (turn off to save data)', subtitleSetting: 'Subtitles', subtitleSettingSub: 'This language turns on by itself when a video starts (else English). Change it any time in the player.', autoUpdates: 'updates automatically', newAppVersion: 'A new version of Janala is out — please download it once', updateReady: 'Janala has been updated ✨', download: 'Download', reloadNow: 'Show now', appVersion: 'Version', nativePlayer: 'Janala player (all formats, audio & subtitle switching)', director: 'Director', cast: 'Cast', qrNotFound: 'No QR code found in the photo, try again', qrPhotoHint: "Take a photo of the server's QR code", qrTakePhoto: 'Take photo', newServersFound: 'new servers found', discovering: 'Looking for BDIX servers', foundSoFar: 'found', findAgain: 'Search all servers again', networkChanged: 'New internet: {isp} — showing the servers that work here', serversUpdating: 'Updating your server list so new servers show up (at most every 6 hours). You can keep watching.', addMore: 'Know another server? Add it (optional)', notReachable: 'Not reachable from your ISP', notSupported: "The site opens, but no movie server Janala can read was found on it. Add the FTP / movie server's own link, or send the link on Telegram and we'll add it.", items: 'titles', rescan: 'Rescan', remove: 'Remove',
  welcome: 'Welcome to Janala', welcomeSub: 'Every FTP and live TV server on your ISP — in one place, free.',
  findingServers: 'Finding servers that work on your internet…', found: 'Found', start: 'Start watching', skip: 'Later',
  chooseServer: 'Server & quality', favServerAdd: 'Make this server a favourite', favServerOn: 'Favourite server (its files first)', episodes: 'Episodes', episode: 'Episode', watched: 'Watched', markedWatched: 'Marked as watched ✓', subSize: 'Subtitle size', subBigger: 'Bigger', subSmaller: 'Smaller', subColor: 'Subtitle colour', markedUnwatched: 'Marked as not watched', holdToMark: 'Press and hold: mark as watched / not watched', episodesWatched: 'episodes watched', seasonDone: 'Season watched ✓', minLeft: 'min left', upNext: 'Up next', season: 'Season', openExternal: 'Open in VLC / MX Player',
  playError: "This video can't play here", tryNext: 'Try another server', openSite: 'Open website', subAudio: 'Subtitles / Audio', subtitle: 'Subtitles', audio: 'Audio', off: 'Off', loadSubtitle: 'Add my subtitle file (.srt .ass .ssa .vtt)', subOn: 'Subtitle on:', pickSubFile: 'Choose a .srt, .ass, .ssa or .vtt file', tracksHint: "Browsers can't switch audio/subtitles inside MKV files — the Janala Android player or VLC can", close: 'Close',
  emptyTitle: 'Nothing here yet', emptySub: 'Add one server — everything else is automatic.',
  scanning: 'Looking for new titles', language: 'Language', share: 'Share servers I add with everyone',
  shareSub: 'Only the server address is shared — never passwords or sessions. IPTV lists: you are asked first.',
  shareListAsk: 'Share this IPTV list with everyone?', shareListSub: "Don't share a list you paid for or your own private link.", shareListNo: 'No, only for me', shareListYes: 'Yes, share', hub: 'Hub (PC) address', introSound: 'Intro sound', introSoundSub: 'The window-opening sound when the app starts', extPlayer: 'Always use external player',
  about: 'About', disclaimer: 'Janala stores no videos; it only shows the servers your ISP already provides.',
  allChannels: 'All', tvVoiceHint: 'Hold the remote\'s 🎤 and say the name — or type it', searchPhTv: 'Movie, series, channel or actor name…', liveHintTv: 'change channel · ↑ ↓ category · OK play · RETURN hide', oneAudio: 'No other audio track found in this video.', quality: 'Quality', oneQuality: 'No other quality of this video on the servers.', voiceUnavailable: "Voice search isn't available on this device — type the name instead.", tapSound: 'Tap for sound', liveFit: 'Whole picture', liveFill: 'Fill screen', offAir: 'This channel is off air right now. Try another one.', needApp: "This website can't open BDIX servers directly", needAppSub: 'Install the Android/TV app or run Janala Hub on a PC.',
  added: 'Added', partnerFound: 'partner servers found too', newBadge: 'NEW', serversOnline: 'servers online', checkingIps: 'Checking server IPs…',
  subPos: 'Subtitle position', subHigher: 'Higher', subLower: 'Lower', subBottom: 'Bottom (normal)', subReset: 'Reset', subDragHint: 'Or press and hold the subtitles and drag', subDragNow: 'Drag the subtitles up or down', subSaved: 'Subtitle position saved',
};

export type TKey = keyof Dict;
export const t = (k: TKey) => (settings.get().lang === 'en' ? en : bn)[k];
/** always English (the player: short words everyone knows) */
export const tEn = (k: TKey) => en[k];

let texts: Map<string, string> | null = null;
/** the key of one of Janala's own fixed words ("Settings" → "settings"); '' for anything else, e.g. a title */
export function keyOfText(s: string): string {
  texts ??= new Map([en, bn].flatMap((d) => Object.entries(d).map(([k, v]) => [v, k] as [string, string])));
  return texts.get(s.trim()) ?? '';
}

export function useLang() {
  return useSyncExternalStore(settings.subscribe, () => settings.get().lang);
}
