package net.janala.app;

import android.content.Context;
import android.view.View;
import android.view.ViewGroup;

/** Buttons side by side, right-aligned; the ones that don't fit go to the next line (#120). */
final class WrapRow extends ViewGroup {
    private final int gap;

    WrapRow(Context c, int gapPx) {
        super(c);
        gap = gapPx;
    }

    /** index after the last child of the line that starts at [from]; hidden children take no room */
    static int lineEnd(int[] widths, int from, int max, int gap) {
        int used = 0, i = from;
        for (; i < widths.length; i++) {
            if (widths[i] < 0) continue; // hidden
            int need = used == 0 ? widths[i] : used + gap + widths[i];
            if (used > 0 && need > max) break;
            used = need;
        }
        return i;
    }

    private int[] widths() {
        int[] w = new int[getChildCount()];
        for (int i = 0; i < w.length; i++) w[i] = getChildAt(i).getVisibility() == GONE ? -1 : getChildAt(i).getMeasuredWidth();
        return w;
    }

    private int lineHeight(int from, int to) {
        int h = 0;
        for (int i = from; i < to; i++) if (getChildAt(i).getVisibility() != GONE) h = Math.max(h, getChildAt(i).getMeasuredHeight());
        return h;
    }

    @Override protected void onMeasure(int wSpec, int hSpec) {
        int width = MeasureSpec.getSize(wSpec), max = width - getPaddingLeft() - getPaddingRight();
        int any = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED), most = MeasureSpec.makeMeasureSpec(max, MeasureSpec.AT_MOST);
        for (int i = 0; i < getChildCount(); i++) if (getChildAt(i).getVisibility() != GONE) getChildAt(i).measure(most, any);
        int[] w = widths();
        int h = getPaddingTop() + getPaddingBottom();
        for (int from = 0; from < w.length; ) {
            int to = lineEnd(w, from, max, gap);
            h += lineHeight(from, to) + (from > 0 ? gap : 0);
            from = to;
        }
        setMeasuredDimension(width, resolveSize(h, hSpec));
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int[] w = widths();
        int max = r - l - getPaddingLeft() - getPaddingRight(), y = getPaddingTop();
        for (int from = 0; from < w.length; ) {
            int to = lineEnd(w, from, max, gap), used = 0;
            for (int i = from; i < to; i++) if (w[i] >= 0) used += w[i] + (used > 0 ? gap : 0);
            int x = r - l - getPaddingRight() - used, lh = lineHeight(from, to);
            for (int i = from; i < to; i++) {
                if (w[i] < 0) continue;
                View c = getChildAt(i);
                int cy = y + (lh - c.getMeasuredHeight()) / 2;
                c.layout(x, cy, x + w[i], cy + c.getMeasuredHeight());
                x += w[i] + gap;
            }
            y += lh + gap;
            from = to;
        }
    }
}
