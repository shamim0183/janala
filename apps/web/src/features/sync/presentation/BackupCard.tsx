import { Download, Upload } from 'lucide-react';
import { useRef, useState } from 'react';
import { Button } from '../../../components/ui';
import { BACKUP_MAX_BYTES, backupCounts, backupName, cleanBackup, type Backup } from '../../../lib/backup';
import { rebuildCatalog } from '../../../lib/engine';
import { useLang } from '../../../lib/i18n';
import { saveTextFile } from '../../../lib/native';
import { isTV } from '../../../lib/platform';
import { toast } from '../../../lib/store';
import { makeBackup, restoreBackup } from '../../../lib/sync';

/** Backup to a file / restore from one (#148): for when no linked device is left to sync from. TVs have no files to pick. */
export function BackupCard() {
  const bn = useLang() === 'bn';
  const file = useRef<HTMLInputElement>(null);
  const [found, setFound] = useState<Backup | null>(null);
  if (isTV()) return null;

  const save = async () => {
    const b = makeBackup();
    const r = await saveTextFile(backupName(b.at), JSON.stringify(b));
    if (r === 'saved') toast(bn ? 'ব্যাকআপ ফাইল সেভ হয়েছে ✓ ফাইলটা নিরাপদ জায়গায় রাখুন' : 'Backup file saved ✓ Keep it somewhere safe', 'ok');
    else if (r === 'old') toast(bn ? 'এর জন্য অ্যাপের নতুন ভার্সন লাগবে, আগে আপডেট করুন' : 'This needs the new app version, please update first', 'err');
    else if (r === 'failed') toast(bn ? 'ফাইলটা সেভ করা গেল না' : 'Could not save the file', 'err');
  };

  const open = async (f?: File) => {
    if (!f) return;
    let b: Backup | null = null;
    try {
      if (f.size <= BACKUP_MAX_BYTES) b = cleanBackup(JSON.parse(await f.text()), Date.now());
    } catch {
      /* not JSON */
    }
    setFound(b);
    if (!b) toast(bn ? 'এটা জানালার ব্যাকআপ ফাইল নয়' : 'This is not a Janala backup file', 'err');
  };

  const n = found && backupCounts(found);
  return (
    <div className="space-y-4 rounded-2xl border border-white/10 bg-white/5 p-5">
      <h3 className="text-lg font-bold">{bn ? 'ফাইলে ব্যাকআপ' : 'Backup file'}</h3>
      <p className="text-sm text-white/65">
        {bn
          ? 'হিস্ট্রি, Watchlist, পছন্দ, লাইভ টিভির ♥ চ্যানেল আর সেটিংস একটা ফাইলে রাখুন। সব ডিভাইস হারালেও নতুন ডিভাইসে সেই ফাইল থেকে ফিরে পাবেন, Janala Next-এও। নিজে যোগ করা সার্ভার আর সাপোর্টার কোড ফাইলে থাকে না।'
          : 'Keep your history, Watchlist, favourites, Live TV ♥ channels and settings in one file. Even with every device gone, a new one gets them back from it, in Janala Next too. Servers you added yourself and your supporter code are not in the file.'}
      </p>
      {found && n ? (
        <div className="space-y-3 rounded-xl bg-black/40 p-4 ring-1 ring-white/15">
          <p className="text-sm text-white/85">
            {bn
              ? `${new Date(found.at).toLocaleDateString('bn-BD')} তারিখের ব্যাকআপ: ${n.history}টি হিস্ট্রি, ${n.lists}টি তালিকার মুভি-সিরিজ, ${n.live}টি ♥ চ্যানেল। সব ফিরে আসবে, পরে মুছে ফেলাগুলোও। পরে যা যোগ করেছেন তা থাকবে। সেটিংস ফাইলের মতো হয়ে যাবে।`
              : `Backup of ${new Date(found.at).toLocaleDateString('en-GB')}: ${n.history} history entries, ${n.lists} listed titles, ${n.live} ♥ channels. They all come back, also the ones you removed since. What you added since stays. Settings change to the ones in the file.`}
          </p>
          <div className="flex flex-wrap gap-2">
            <Button
              variant="primary"
              onPress={() => {
                restoreBackup(found);
                setFound(null);
                window.setTimeout(rebuildCatalog, 60);
                toast(bn ? 'ব্যাকআপ ফিরিয়ে আনা হয়েছে ✓' : 'Backup restored ✓', 'ok');
              }}
            >
              {bn ? 'ফিরিয়ে আনুন' : 'Restore'}
            </Button>
            <Button variant="glass" onPress={() => setFound(null)}>
              {bn ? 'বাতিল' : 'Cancel'}
            </Button>
          </div>
        </div>
      ) : (
        <div className="flex flex-wrap gap-2">
          <Button variant="primary" icon={<Download className="h-4 w-4" />} onPress={() => void save()}>
            {bn ? 'ব্যাকআপ সেভ করুন' : 'Save backup'}
          </Button>
          <Button variant="glass" icon={<Upload className="h-4 w-4" />} onPress={() => file.current?.click()}>
            {bn ? 'ফাইল থেকে ফিরিয়ে আনুন' : 'Restore from file'}
          </Button>
        </div>
      )}
      {/* no "accept": some Android file pickers grey out .json files */}
      <input
        ref={file}
        type="file"
        className="hidden"
        onChange={(e) => {
          void open(e.target.files?.[0]);
          e.target.value = '';
        }}
      />
    </div>
  );
}
