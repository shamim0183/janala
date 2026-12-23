import type { Row as RowT } from '@janala/core';
import { ChevronRight, X } from 'lucide-react';
import { memo } from 'react';
import { useNavigate } from 'react-router-dom';
import { removeProgress } from '../../../lib/engine';
import { useLang } from '../../../lib/i18n';
import { isOldEngine, isTV } from '../../../lib/platform';
import { TitleCard } from './TitleCard';
import { F, Zone } from '../../../components/ui';

const LITE = isOldEngine();
const TV = isTV();
/** TV / Lite mode keeps fewer focusable cards mounted per Home row so remote D-pad stays instant (full list in "See all"). */
const LITE_ROW_LIMIT = 10;

export const Row = memo(function Row({ row, onRowFocus }: { row: RowT; onRowFocus?: () => void }) {
  const lang = useLang();
  const nav = useNavigate();
  const list = LITE && row.items.length > LITE_ROW_LIMIT ? row.items.slice(0, LITE_ROW_LIMIT) : row.items;
  return (
    <Zone as="section" className="row-section mb-6 md:mb-9">
      <div className="mb-2 flex items-end justify-between px-4 md:px-12">
        <h2 className="text-lg font-bold tracking-tight md:text-2xl">{lang === 'bn' ? row.titleBn : row.title}</h2>
        {row.id !== 'continue' && (
          <F
            onFocused={onRowFocus}
            onPress={() => nav('/browse/' + row.id)}
            className="flex items-center gap-1 rounded-lg px-2 py-1 text-sm text-white/60 hover:text-white [&.is-focused]:bg-white/15 [&.is-focused]:text-white [&.is-focused]:ring-2 [&.is-focused]:ring-white"
          >
            {lang === 'bn' ? 'সব দেখুন' : 'See all'} <ChevronRight className="h-4 w-4" />
          </F>
        )}
      </div>
      <div data-keep={row.id} className={`no-scrollbar flex gap-2.5 overflow-x-auto px-4 py-3 md:gap-3.5 md:px-12 ${LITE ? '' : 'scroll-smooth'}`}>
        {list.map((tt, i) =>
          row.id === 'continue' && TV ? (
            <div key={tt.key} className="flex shrink-0 flex-col gap-2">
              <TitleCard title={tt} index={i} onFocused={onRowFocus} />
              <F
                onFocused={onRowFocus}
                onPress={() => removeProgress(tt.key)}
                className="flex w-full items-center justify-center gap-1 rounded-lg bg-white/10 py-1.5 text-xs font-semibold text-white/75 hover:bg-red-600 hover:text-white [&.is-focused]:scale-105 [&.is-focused]:bg-red-600 [&.is-focused]:text-white [&.is-focused]:ring-2 [&.is-focused]:ring-white"
              >
                <X className="h-3.5 w-3.5" />
                {lang === 'bn' ? 'সরান' : 'Remove'}
              </F>
            </div>
          ) : (
            <TitleCard
              key={tt.key}
              title={tt}
              index={i}
              onFocused={onRowFocus}
              onRemove={row.id === 'continue' ? () => removeProgress(tt.key) : undefined}
            />
          ),
        )}
      </div>
    </Zone>
  );
});
