/**
 * Install guide pages of the website, one per device, in Bangla (/guide/…) and English (/en/guide/…).
 * Plain HTML with the text in it. make-site.mjs writes them to site/public and adds them to sitemap.xml.
 * The Bangla Samsung guide is the hand-made page site/static/tv.html (/tv).
 */
const SITE = 'https://janalabd.cv';
export const UPDATED = '2026-12-23';

const NEXT = '/download/next/';
const DL = '/download/';

const guides = [
  {
    id: 'android',
    bn: {
      nav: 'Android ফোন',
      title: 'Android ফোনে জানালা (Janala) বসানোর গাইড',
      desc: 'Android ফোনে জানালা (Janala) অ্যাপ বসানোর সহজ গাইড: কোন APK নেবেন, Unknown apps আর Play Protect-এর লেখা এলে কী করবেন, আর প্রথমবার চালু করার ধাপ।',
      lead: 'তিন-চার মিনিটের কাজ। ফোনটা আপনার বাসার WiFi বা ব্রডব্যান্ড লাইনে থাকলে ভালো, কারণ BDIX সার্ভার মোবাইল ডেটায় চলে না।',
      files: [
        [NEXT + 'Janala-Next-armv7.apk', 'Janala Next (Android 11 বা নতুন)'],
        [DL + 'Janala-Android.apk', 'Normal Janala (Android 10 বা পুরোনো)'],
      ],
      steps: [
        ['আপনার Android ভার্সন দেখুন', ['ফোনের <b>Settings → About phone → Android version</b> খুলুন।', '১১ বা নতুন হলে <b>Janala Next</b> নিন। ১০ বা পুরোনো হলে, কিংবা ফোনের RAM কম হলে <b>Normal Janala</b> নিন।']],
        ['APK ফাইলটা নামান', ['উপরের বাটন থেকে আপনার ফাইলটা নামান।', 'Browser "এই ধরনের ফাইল ক্ষতিকর হতে পারে" বললে <b>Download anyway</b> চাপুন। Play Store-এর বাইরের সব APK-তেই এটা আসে।']],
        ['Install করুন', ['ফাইলটা খুলে <b>Install</b> চাপুন।', '"Unknown apps" চাইলে <b>Settings → Allow from this source</b> চালু করে ফিরে আসুন।', '"App scan recommended" দেখালে <b>Scan app</b> চাপুন, স্ক্যান শেষে <b>Install</b>।']],
        ['প্রথমবার চালু করুন', ['অ্যাপটা খুলুন। আপনার লাইনে কোন কোন সার্ভার চলে তা নিজেই খুঁজে নেবে।', 'খোঁজা শেষ হলে মুভি, সিরিজ আর লাইভ টিভি আলাদা আলাদা অংশে পাবেন।']],
      ],
      faq: [
        ['কোনো সার্ভার পাওয়া যায়নি, কী করব?', 'আগে দেখুন ফোনটা মোবাইল ডেটায় নয়, বাসার WiFi-তে আছে কি না, আর VPN বন্ধ আছে কি না। তারপরও না এলে আপনার ISP-র FTP পেজের ঠিকানা অ্যাপের সার্ভার অংশে যোগ করুন।'],
        ['আপডেট কীভাবে করব?', 'নতুন ভার্সন এলে অ্যাপ নিজেই জানায়, আপডেট অ্যাপের ভেতর থেকেই করা যায়।'],
      ],
    },
    en: {
      nav: 'Android phone',
      title: 'How to install Janala on an Android phone',
      desc: 'Install the Janala app on an Android phone: which APK to choose, what to do about the Unknown apps and Play Protect messages, and the first start.',
      lead: 'It takes three or four minutes. Keep the phone on your home WiFi or broadband line, because BDIX servers don’t work on mobile data.',
      files: [
        [NEXT + 'Janala-Next-armv7.apk', 'Janala Next (Android 11 or newer)'],
        [DL + 'Janala-Android.apk', 'Normal Janala (Android 10 or older)'],
      ],
      steps: [
        ['Check your Android version', ['Open <b>Settings → About phone → Android version</b>.', 'Take <b>Janala Next</b> for Android 11 or newer. Take <b>Normal Janala</b> for Android 10 or older, or if the phone has little RAM.']],
        ['Download the APK', ['Use the button above for your version.', 'If the browser says this type of file can be harmful, tap <b>Download anyway</b>. It says so for every APK from outside the Play Store.']],
        ['Install it', ['Open the file and tap <b>Install</b>.', 'If it asks about "Unknown apps", switch on <b>Settings → Allow from this source</b> and go back.', 'If "App scan recommended" appears, tap <b>Scan app</b>, then <b>Install</b>.']],
        ['Start it for the first time', ['Open the app. It looks for the servers that work on your line by itself.', 'When it has finished, movies, series and live TV each have their own section.']],
      ],
      faq: [
        ['No servers were found. What now?', 'Check that the phone is on home WiFi and not on mobile data, and that any VPN is off. If there is still nothing, add the address of your ISP’s FTP page in the app’s servers section.'],
        ['How do I update it?', 'The app tells you when there is a new version, and you update from inside the app.'],
      ],
    },
  },
  {
    id: 'android-tv',
    bn: {
      nav: 'Android TV',
      title: 'Android TV ও Google TV-তে জানালা (Janala) বসানোর গাইড',
      desc: 'Android TV, Google TV আর TV বক্সে জানালা (Janala) বসানোর গাইড: Downloader অ্যাপ বা পেনড্রাইভ দিয়ে, আর আপনার TV-র জন্য কোন ফাইলটা ঠিক।',
      lead: 'Mi, TCL, Walton, Sony-সহ Android TV বা Google TV আছে এমন TV আর TV বক্সের জন্য। Samsung আর LG TV-র গাইড আলাদা, নিচে link আছে।',
      files: [
        [NEXT + 'Janala-Next-TV-armv7.apk', 'Janala Next TV (Android 11 বা নতুন)'],
        [DL + 'Janala-Android.apk', 'Normal Janala (Android 10 বা পুরোনো, কম RAM)'],
      ],
      steps: [
        ['TV-র Android ভার্সন দেখুন', ['TV-র <b>Settings → System → About → Android TV OS version</b> খুলুন। কিছু TV-তে এটা <b>Device Preferences → About</b>-এ থাকে।', '১১ বা নতুন হলে <b>Janala Next TV</b>। ১০ বা পুরোনো হলে, কিংবা ১–২ জিবি RAM-এর বক্স হলে <b>Normal Janala</b>।']],
        ['উপায় ১: পেনড্রাইভ দিয়ে', ['ফোন বা PC-তে উপরের ফাইলটা নামিয়ে পেনড্রাইভে নিন।', 'পেনড্রাইভ TV-তে লাগিয়ে TV-র <b>File Manager</b> অ্যাপ দিয়ে ফাইলটা খুলুন।', '"Unknown apps" চাইলে File Manager-এর জন্য <b>Allow</b> দিন, তারপর <b>Install</b>।']],
        ['উপায় ২: Downloader অ্যাপ দিয়ে', ['TV-র Play Store থেকে <b>Downloader</b> (AFTVnews) নিন আর storage-এর অনুমতি দিন।', 'ঠিকানার ঘরে লিখুন <code>janalabd.cv/download/next/Janala-Next-TV-armv7.apk</code>। পুরোনো TV হলে <code>janalabd.cv/download/Janala-Android.apk</code>।', 'নামা শেষ হলে <b>Install</b> চাপুন।']],
        ['রিমোট দিয়ে চালান', ['TV-র অ্যাপের তালিকা থেকে <b>Janala</b> খুলুন। সার্ভার খোঁজা শেষ হতে দিন।', 'লাইভ টিভিতে রিমোটের CH+ / CH− দিয়ে চ্যানেল বদলানো যায়।']],
      ],
      faq: [
        ['Next চালিয়ে TV ধীর লাগলে?', 'Normal Janala নিন, ওটা হালকা। দুটো আলাদা অ্যাপ, তাই একসাথে দুটোই রাখা যায়।'],
        ['"App not installed" দেখালে?', 'TV-তে জায়গা কম থাকলে এমন হয়, তাই অপ্রয়োজনীয় অ্যাপ মুছে আবার চেষ্টা করুন। Android 10 বা পুরোনো TV-তে Next-এর বদলে Normal Janala নিন।'],
      ],
    },
    en: {
      nav: 'Android TV',
      title: 'How to install Janala on Android TV and Google TV',
      desc: 'Install Janala on Android TV, Google TV or a TV box, with a USB drive or the Downloader app, and find out which file is right for your TV.',
      lead: 'For TVs and boxes that run Android TV or Google TV, such as Mi, TCL, Walton and Sony. Samsung and LG TVs have their own guides, linked below.',
      files: [
        [NEXT + 'Janala-Next-TV-armv7.apk', 'Janala Next TV (Android 11 or newer)'],
        [DL + 'Janala-Android.apk', 'Normal Janala (Android 10 or older, low RAM)'],
      ],
      steps: [
        ['Check the Android version of the TV', ['Open <b>Settings → System → About → Android TV OS version</b> on the TV. On some TVs it is in <b>Device Preferences → About</b>.', 'Take <b>Janala Next TV</b> for 11 or newer. Take <b>Normal Janala</b> for 10 or older, or for a box with 1–2 GB of RAM.']],
        ['Option 1: with a USB drive', ['Download the file above on a phone or PC and copy it to a USB drive.', 'Plug the drive into the TV and open the file with the TV’s <b>File Manager</b> app.', 'If it asks about "Unknown apps", choose <b>Allow</b> for File Manager, then <b>Install</b>.']],
        ['Option 2: with the Downloader app', ['Get <b>Downloader</b> (by AFTVnews) from the Play Store on the TV and give it storage permission.', 'In the address box type <code>janalabd.cv/download/next/Janala-Next-TV-armv7.apk</code>. On an older TV type <code>janalabd.cv/download/Janala-Android.apk</code>.', 'When the download ends, choose <b>Install</b>.']],
        ['Use it with the remote', ['Open <b>Janala</b> from the TV’s app list and let it finish looking for servers.', 'In live TV, CH+ and CH− on the remote change the channel.']],
      ],
      faq: [
        ['What if Next feels slow on my TV?', 'Take Normal Janala, which is lighter. They are separate apps, so you can keep both.'],
        ['What if it says "App not installed"?', 'This can happen when the TV is short of space, so remove apps you don’t need and try again. On Android 10 or older take Normal Janala instead of Next.'],
      ],
    },
  },
  {
    id: 'samsung',
    en: {
      nav: 'Samsung TV',
      title: 'How to install Janala on a Samsung TV (Tizen)',
      desc: 'Install Janala on a Samsung Smart TV from 2018 or later: switch on Developer Mode, install with Apps2Samsung, and fix the common problems.',
      lead: 'For Samsung Smart TVs from 2018 or later. The first time takes 10 to 15 minutes. The TV and your PC or phone must be on the same WiFi, and you need a free Samsung account.',
      files: [[DL + 'Janala-Samsung.wgt', 'Janala-Samsung.wgt']],
      steps: [
        ['Find the IP address of your PC or phone', ['Use the device you will install from. On Windows open <b>Command Prompt</b>, type <code>ipconfig</code> and read the <b>IPv4 Address</b>.', 'On a phone it is in the details of the WiFi network you are connected to. Write it down.']],
        ['Switch on Developer Mode on the TV', ['Open <b>Apps</b> on the TV and press <b>1 2 3 4 5</b> on the remote.', 'Set Developer Mode to <b>On</b>, type the IP address from step 1 and choose OK.', 'Turn the TV off and on again.']],
        ['Get the two files', ['Download <b>Janala-Samsung.wgt</b> with the button above. Don’t unzip it or zip it again.', 'Get <a href="https://github.com/Apps2Samsung/Apps2Samsung" rel="noopener">Apps2Samsung</a> for your PC or phone.']],
        ['Install it on the TV', ['Open Apps2Samsung, choose your TV, and choose Janala-Samsung.wgt as your own file.', 'Press <b>Install</b>. The first time it asks for your Samsung account, to make a certificate for your TV.', 'Janala then appears among the TV’s apps.']],
      ],
      faq: [
        ['Can I install it from a USB drive?', 'No. Samsung TVs don’t install apps from a USB drive.'],
        ['My Samsung TV is older than 2018. What can I do?', 'The app doesn’t run on it. Use an Android TV box, or run Janala Hub on a Windows PC and open its address in the TV’s browser.'],
      ],
    },
  },
  {
    id: 'lg',
    bn: {
      nav: 'LG TV',
      title: 'LG TV-তে জানালা (Janala) বসানোর গাইড (webOS)',
      desc: 'LG Smart TV (webOS)-তে জানালা (Janala) বসানোর গাইড: Developer Mode অ্যাপ, webOS Dev Manager দিয়ে install, আর Developer Mode-এর সময় শেষ হলে কী করবেন।',
      lead: 'একটা PC আর ফ্রি LG অ্যাকাউন্ট লাগবে। TV আর PC একই WiFi-তে রাখুন।',
      files: [[DL + 'Janala-LG.ipk', 'Janala-LG.ipk']],
      steps: [
        ['TV-তে Developer Mode চালু করুন', ['TV-র <b>LG Content Store</b> থেকে <b>Developer Mode</b> অ্যাপটা নিন।', 'অ্যাপে LG অ্যাকাউন্ট দিয়ে লগইন করে <b>Dev Mode Status</b> চালু করুন। TV নিজে বন্ধ হয়ে আবার চালু হবে।', 'আবার অ্যাপটা খুলে <b>Key Server</b> চালু করুন।']],
        ['PC-তে webOS Dev Manager নিন', ['<a href="https://github.com/webosbrew/dev-manager-desktop" rel="noopener">webOS Dev Manager</a> নামিয়ে PC-তে চালু করুন।', '<b>Add device</b> চেপে TV যোগ করুন। TV-র IP আর Passphrase, Developer Mode অ্যাপেই লেখা থাকে।']],
        ['জানালা বসান', ['উপরের বাটন থেকে <b>Janala-LG.ipk</b> নামান।', 'webOS Dev Manager-এ TV-টা বেছে <b>Apps → Install</b> চেপে ফাইলটা দিন।', 'TV-র অ্যাপের তালিকায় Janala চলে আসবে।']],
      ],
      faq: [
        ['কিছুদিন পর অ্যাপটা উঠে গেলে?', 'LG-র Developer Mode-এর একটা সময়সীমা আছে। সময় শেষ হওয়ার আগে TV-র Developer Mode অ্যাপে গিয়ে সময় বাড়িয়ে নিন (Extend)।'],
        ['Install না করে দেখা যায়?', 'হ্যাঁ। Windows PC-তে Janala Hub চালিয়ে, ওর দেখানো ঠিকানাটা LG TV-র browser-এ লিখলেই চলবে।'],
      ],
    },
    en: {
      nav: 'LG TV',
      title: 'How to install Janala on an LG TV (webOS)',
      desc: 'Install Janala on an LG Smart TV (webOS): the Developer Mode app, installing with webOS Dev Manager, and what to do when Developer Mode runs out.',
      lead: 'You need a PC and a free LG account. Keep the TV and the PC on the same WiFi.',
      files: [[DL + 'Janala-LG.ipk', 'Janala-LG.ipk']],
      steps: [
        ['Switch on Developer Mode on the TV', ['Get the <b>Developer Mode</b> app from the <b>LG Content Store</b> on the TV.', 'Sign in with your LG account and switch on <b>Dev Mode Status</b>. The TV restarts by itself.', 'Open the app again and switch on <b>Key Server</b>.']],
        ['Get webOS Dev Manager on the PC', ['Download and start <a href="https://github.com/webosbrew/dev-manager-desktop" rel="noopener">webOS Dev Manager</a>.', 'Press <b>Add device</b> and add the TV. Its IP address and passphrase are shown in the Developer Mode app.']],
        ['Install Janala', ['Download <b>Janala-LG.ipk</b> with the button above.', 'In webOS Dev Manager choose the TV, then <b>Apps → Install</b>, and pick the file.', 'Janala appears in the TV’s app list.']],
      ],
      faq: [
        ['What if the app disappears after a while?', 'LG’s Developer Mode has a time limit. Open the Developer Mode app on the TV and extend it before it runs out.'],
        ['Can I watch without installing?', 'Yes. Run Janala Hub on a Windows PC and type the address it shows into the LG TV’s browser.'],
      ],
    },
  },
  {
    id: 'windows',
    bn: {
      nav: 'Windows PC',
      title: 'Windows PC-তে জানালা (Janala) চালানোর গাইড',
      desc: 'Windows 10 ও 11-এ জানালা (Janala) চালানোর গাইড: শুধু PC-তে দেখতে Janala Next, আর বাসার TV ও iPhone-এও দেখাতে Janala Hub।',
      lead: 'Windows-এর জন্য দুটো ফাইল আছে। শুধু এই PC-তে দেখলে <b>Janala Next</b> নিন। PC থেকে বাসার TV, ফোন বা iPhone-এও দেখাতে চাইলে <b>Janala Hub</b> নিন।',
      files: [
        [NEXT + 'Janala-Next-Windows.zip', 'Janala Next (এই PC-তে দেখতে)'],
        [DL + 'Janala-Windows.zip', 'Janala Hub (বাসার TV-তেও দেখাতে)'],
      ],
      steps: [
        ['ZIP নামিয়ে খুলুন', ['উপর থেকে ফাইলটা নামান।', 'ফাইলে right-click করে <b>Extract All</b> চাপুন। ZIP-এর ভেতর থেকে সরাসরি চালাবেন না।']],
        ['অ্যাপ চালু করুন', ['Extract করা ফোল্ডারে Janala-র <b>.exe</b> ফাইলে ডাবল-ক্লিক করুন।', 'নীল "Windows protected your PC" এলে <b>More info → Run anyway</b> চাপুন।']],
        ['Hub দিয়ে TV বা ফোনে দেখুন', ['Hub চালু হলে একটা ঠিকানা আর QR কোড দেখায়।', 'একই WiFi-র TV-র browser-এ ঠিকানাটা লিখুন, বা ফোন দিয়ে QR স্ক্যান করুন।', 'PC যতক্ষণ চালু থাকবে, ততক্ষণ চলবে।']],
      ],
      faq: [
        ['"Run anyway" চাপতে হয় কেন?', 'নতুন আর কম পরিচিত অ্যাপে Windows এই সতর্কতা দেখায়। ফাইল শুধু janalabd.cv বা Janala-র GitHub থেকে নেবেন।'],
        ['TV-তে ঠিকানাটা খোলে না কেন?', 'TV আর PC একই WiFi-তে আছে কি না দেখুন। Windows Firewall অনুমতি চাইলে <b>Private networks</b>-এ Allow দিন।'],
      ],
    },
    en: {
      nav: 'Windows PC',
      title: 'How to run Janala on a Windows PC',
      desc: 'Run Janala on Windows 10 and 11: Janala Next to watch on the PC itself, or Janala Hub to watch on your home TV and iPhone too.',
      lead: 'There are two files for Windows. Take <b>Janala Next</b> to watch on this PC only. Take <b>Janala Hub</b> to watch on your home TV, phone or iPhone from the PC too.',
      files: [
        [NEXT + 'Janala-Next-Windows.zip', 'Janala Next (watch on this PC)'],
        [DL + 'Janala-Windows.zip', 'Janala Hub (watch on your TV too)'],
      ],
      steps: [
        ['Download and unzip', ['Download the file above.', 'Right-click it and choose <b>Extract All</b>. Don’t run it from inside the ZIP.']],
        ['Start the app', ['Double-click Janala’s <b>.exe</b> file in the extracted folder.', 'If the blue "Windows protected your PC" window appears, choose <b>More info → Run anyway</b>.']],
        ['Watch on a TV or phone with the Hub', ['When the Hub starts, it shows an address and a QR code.', 'Type the address into the browser of a TV on the same WiFi, or scan the QR code with a phone.', 'It works for as long as the PC is on.']],
      ],
      faq: [
        ['Why do I have to choose "Run anyway"?', 'Windows shows this warning for new and little-known apps. Only take the file from janalabd.cv or Janala’s GitHub.'],
        ['Why doesn’t the address open on my TV?', 'Check that the TV and the PC are on the same WiFi. If Windows Firewall asks, allow Janala on <b>Private networks</b>.'],
      ],
    },
  },
];

// address of a guide in one language; the Bangla Samsung guide is /tv
const path = (id, lang) => (lang === 'en' ? `/en/guide/${id}` : id === 'samsung' ? '/tv' : `/guide/${id}`);
const esc = (s) => s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
const bnNum = (n) => String(n).replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[d]);

const T = {
  bn: { back: '← ডাউনলোড পেজ', home: '/', name: 'জানালা', help: 'সমস্যা হলে', more: 'অন্য ডিভাইসের গাইড', other: 'English', foot: 'জানালা কোনো মুভি রাখে না বা আপলোড করে না, শুধু আপনার ISP-র সার্ভারগুলো সাজিয়ে দেখায়।', ask: 'আটকে গেলে <a href="https://t.me/+81JRX2cBNJFhNWM1" rel="noopener">Telegram গ্রুপে</a> জিজ্ঞেস করুন।', samsung: 'Samsung TV' },
  en: { back: '← Downloads', home: '/en', name: 'Janala', help: 'If something goes wrong', more: 'Guides for other devices', other: 'বাংলা', foot: 'Janala doesn’t store or upload any movies. It only organizes the servers of your own ISP.', ask: 'Stuck? Ask in the <a href="https://t.me/+81JRX2cBNJFhNWM1" rel="noopener">Telegram group</a>.', samsung: 'Samsung TV' },
};

function page(g, lang) {
  const c = g[lang];
  const t = T[lang];
  const url = SITE + path(g.id, lang);
  const other = lang === 'en' ? 'bn' : 'en';
  const crumbs = { '@context': 'https://schema.org', '@type': 'BreadcrumbList', itemListElement: [[t.name, SITE + t.home], [c.nav, url]].map(([name, item], i) => ({ '@type': 'ListItem', position: i + 1, name, item })) };
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>${esc(c.title)}</title>
<meta name="description" content="${esc(c.desc)}" />
<meta name="robots" content="index,follow,max-image-preview:large" />
<link rel="canonical" href="${url}" />
<link rel="alternate" hreflang="bn-BD" href="${SITE}${path(g.id, 'bn')}" />
<link rel="alternate" hreflang="en" href="${SITE}${path(g.id, 'en')}" />
<meta name="theme-color" content="#07070a" />
<meta property="og:type" content="article" />
<meta property="og:site_name" content="জানালা (Janala)" />
<meta property="og:url" content="${url}" />
<meta property="og:locale" content="${lang === 'en' ? 'en_US' : 'bn_BD'}" />
<meta property="og:title" content="${esc(c.title)}" />
<meta property="og:description" content="${esc(c.desc)}" />
<meta property="og:image" content="${SITE}/img/share-${lang}.jpg" />
<meta property="og:image:width" content="1200" />
<meta property="og:image:height" content="630" />
<meta name="twitter:card" content="summary_large_image" />
<script type="application/ld+json">${JSON.stringify(crumbs)}</script>
<link rel="icon" href="/favicon.ico" sizes="48x48" />
<link rel="icon" type="image/svg+xml" href="/icon.svg" />
<link rel="apple-touch-icon" href="/apple-touch-icon.png" />
<link rel="stylesheet" href="/fonts/fonts.css" />
<link rel="stylesheet" href="/guide.css" />
</head>
<body>
<div class="wrap">
  <nav><a class="brand" href="${t.home}"><img src="/icon.svg" alt="" width="38" height="38" />${t.name}</a><a class="back" href="${path(g.id, other)}" hreflang="${other}" lang="${other}">${t.other}</a><a class="back" href="${t.home}#download">${t.back}</a></nav>
  <header>
    <h1>${c.title}</h1>
    <p class="lead">${c.lead}</p>
    <div class="btns">${c.files.map(([href, label], i) => `<a class="btn${i ? ' o' : ''}" href="${href}">↓ ${label}</a>`).join('')}</div>
  </header>
  <main>
${c.steps.map(([h, li], i) => `    <section class="step"><span class="num">${lang === 'en' ? i + 1 : bnNum(i + 1)}</span><h2>${h}</h2><ol>${li.map((x) => `<li>${x}</li>`).join('')}</ol></section>`).join('\n')}
    <h2 class="sec">${t.help}</h2>
${c.faq.map(([q, a]) => `    <details><summary>${q}</summary><div>${a}</div></details>`).join('\n')}
    <p class="ask">${t.ask}</p>
    <h2 class="sec">${t.more}</h2>
    <div class="toc">${guides.filter((x) => x !== g).map((x) => `<a href="${path(x.id, lang)}">${x[lang]?.nav ?? t.samsung}</a>`).join('')}</div>
  </main>
  <footer>${t.foot}</footer>
</div>
</body>
</html>
`;
}

/** [{ path: '/guide/android', html }, …] */
export function guidePages() {
  return guides.flatMap((g) => ['bn', 'en'].filter((l) => g[l]).map((l) => ({ path: path(g.id, l), html: page(g, l) })));
}
