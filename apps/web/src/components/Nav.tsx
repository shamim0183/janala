import {
  Clapperboard,
  Home,
  Radio,
  Search,
  Server,
  Settings,
  Tv,
} from "lucide-react";
import { useLocation, useNavigate } from "react-router-dom";
import { t, useLang, type TKey } from "../lib/i18n";
import { useStore } from "../lib/store";
import { F, Zone } from "./ui";

const ITEMS: { to: string; icon: typeof Home; label: TKey }[] = [
  { to: "/search", icon: Search, label: "search" },
  { to: "/", icon: Home, label: "home" },
  { to: "/browse/movies", icon: Clapperboard, label: "movies" },
  { to: "/browse/series", icon: Tv, label: "series" },
  { to: "/live", icon: Radio, label: "live" },
  { to: "/servers", icon: Server, label: "servers" },
  { to: "/settings", icon: Settings, label: "settings" },
];

export function Logo({ small }: { small?: boolean }) {
  return (
    <div className="flex items-center gap-2 select-none">
      <img
        src="./icon.svg"
        alt="জানালা"
        className={small ? "h-9 w-9" : "h-11 w-11"}
      />
      {!small && (
        <span className="flex flex-col leading-none">
          <span className="font-bn text-[1.65rem] font-semibold">জানালা</span>
          <span className="mt-1 text-[0.6rem] font-semibold tracking-[.45em] text-amber-400">
            JANALA
          </span>
        </span>
      )}
    </div>
  );
}

/** Netflix-style rail: icons only; when the remote enters it, the whole menu opens with names. */
export function SideNav() {
  useLang();
  const nav = useNavigate();
  const { pathname } = useLocation();
  const scan = useStore((s) => s.scan);
  return (
    <Zone
      as="nav"
      focusKey="NAV"
      trapVertical
      className="group/nav fixed inset-y-0 left-0 z-40 hidden w-[4.75rem] flex-col gap-1 px-3.5 py-6 md:flex"
    >
      {/* the open menu's panel spills over the page, but the menu itself stays 76px wide: the remote
          finds what's to its right by the menu's own width (a wide menu trapped it inside) */}
      <div className="pointer-events-none absolute inset-y-0 left-0 -z-10 w-[4.75rem] bg-gradient-to-r from-black via-black/80 to-transparent transition-[width] duration-200 group-[.has-focus]/nav:w-64 group-[.has-focus]/nav:bg-black/95" />
      <div className="mb-6 pl-0.5">
        <Logo small />
      </div>
      {ITEMS.map(({ to, icon: Icon, label }) => {
        const active = to === "/" ? pathname === "/" : pathname.startsWith(to);
        return (
          <F
            key={to}
            onPress={() => nav(to)}
            title={t(label)}
            className={`relative flex h-12 w-12 shrink-0 items-center gap-4 overflow-hidden rounded-2xl pl-3 group-[.has-focus]/nav:w-[13.25rem] ${active ? "text-white" : "text-white/50"} hover:bg-white/10 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black`}
          >
            <Icon
              className="h-6 w-6 shrink-0"
              strokeWidth={active ? 2.4 : 1.8}
            />
            <span className="hidden whitespace-nowrap text-lg font-semibold group-[.has-focus]/nav:inline">
              {t(label)}
            </span>
            {active && (
              <span className="absolute -left-3.5 top-1/2 h-6 w-1 -translate-y-1/2 rounded-full bg-brand" />
            )}
          </F>
        );
      })}
      {/* scanning: a turning green ring at the bottom; the open menu says what's happening */}
      {scan.active && (
        <div
          className="mt-auto flex items-center gap-3 pl-1.5"
          title={t("scanning")}
        >
          <span className="relative grid h-9 w-9 shrink-0 place-items-center">
            <span
              className="absolute inset-0 animate-spin rounded-full border-[3px] border-bd-green/20 border-t-bd-green"
              style={{ animationDuration: "1.1s" }}
            />
            <span className="text-[0.625rem] font-bold text-bd-green">
              {scan.items > 999 ? "1k+" : scan.items || ""}
            </span>
          </span>
          <span className="hidden min-w-0 flex-col leading-tight group-[.has-focus]/nav:flex">
            <span className="whitespace-nowrap text-sm font-semibold text-bd-green">
              {t("scanning")}
            </span>
            <span className="truncate text-xs text-white/50">
              {scan.server}
            </span>
          </span>
        </div>
      )}
    </Zone>
  );
}

export function BottomNav() {
  useLang();
  const nav = useNavigate();
  const { pathname } = useLocation();
  const items = ITEMS; // all 7, Settings included, so it's one tap away on phones
  return (
    <nav className="fixed inset-x-0 bottom-0 z-40 flex justify-around border-t border-white/5 bg-ink-950/90 pb-[env(safe-area-inset-bottom)] backdrop-blur-xl md:hidden">
      {items.map(({ to, icon: Icon, label }) => {
        const active = to === "/" ? pathname === "/" : pathname.startsWith(to);
        return (
          <button
            key={to}
            onClick={() => nav(to)}
            className={`flex min-w-0 flex-1 flex-col items-center gap-0.5 py-2 text-[0.625rem] ${active ? "text-white" : "text-white/45"}`}
          >
            <Icon className="h-5 w-5" strokeWidth={active ? 2.4 : 1.8} />
            <span className="w-full truncate text-center">{t(label)}</span>
          </button>
        );
      })}
    </nav>
  );
}
