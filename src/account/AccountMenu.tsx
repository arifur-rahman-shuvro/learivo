import { useEffect, useId, useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { Avatar } from "../ui-kit/index.ts";
import { canAnimate, MOTION, usePresence } from "../motion/index.ts";
import { useAuth } from "../auth/AuthProvider.tsx";
import { avatarColor, initials } from "../modules/profile/domain/profile.ts";
import type { ProfileRepo } from "../modules/profile/data/repo.ts";
import { openGuide } from "../core/dialogs/guide.ts";
import { useProfile } from "../modules/profile/ui/useProfile.ts";
import { useSharedProfile } from "../modules/profile/ui/ProfileContext.tsx";
import { useSignOut } from "./useSignOut.tsx";

function Item({
  onClick,
  children,
  danger,
  disabled,
}: {
  onClick: () => void;
  children: ReactNode;
  danger?: boolean;
  disabled?: boolean;
}) {
  return (
    <button
      type="button"
      role="menuitem"
      tabIndex={-1}
      disabled={disabled}
      onClick={onClick}
      className={`w-full rounded-control px-3 py-2.5 text-left text-sm font-semibold hover:bg-surface-2 focus-visible:bg-surface-2 ${
        danger ? "text-danger" : ""
      }`}
    >
      {children}
    </button>
  );
}

/**
 * One avatar button in the top bar. It opens a menu with the student's profile, appearance,
 * settings and sign out, so the bar stays short on a phone.
 */
export default function AccountMenu({ repo }: { repo: ProfileRepo }) {
  const { user } = useAuth();
  const out = useSignOut();
  // Use the profile the app already loaded; load our own only where none is shared.
  const shared = useSharedProfile();
  const own = useProfile(repo, { skip: shared !== null });
  const { profile } = shared ?? own;
  const [open, setOpen] = useState(false);
  const box = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const menu = useRef<HTMLDivElement>(null);
  const avatarId = useId();
  const presence = usePresence(open);
  const zoomed = open;
  const email = user?.email ?? "";
  const label = initials(profile.displayName);
  const color = avatarColor(profile.avatar);

  useEffect(() => {
    if (!open) return;
    box.current?.querySelector<HTMLElement>('[role="menuitem"]:not([disabled])')?.focus();
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        setOpen(false);
        trigger.current?.focus();
        return;
      }
      if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;
      const items = Array.from(
        box.current?.querySelectorAll<HTMLElement>('[role="menuitem"]:not([disabled])') ?? [],
      );
      if (items.length === 0) return;
      e.preventDefault();
      const at = items.indexOf(document.activeElement as HTMLElement);
      const next =
        e.key === "ArrowDown" ? (at + 1) % items.length : (at - 1 + items.length) % items.length;
      items[next]?.focus();
    };
    const onDown = (e: MouseEvent) => {
      if (box.current && !box.current.contains(e.target as Node)) setOpen(false);
    };
    document.addEventListener("keydown", onKey);
    document.addEventListener("mousedown", onDown);
    return () => {
      document.removeEventListener("keydown", onKey);
      document.removeEventListener("mousedown", onDown);
    };
  }, [open]);

  // The menu drops out of the avatar and folds back into it.
  useLayoutEffect(() => {
    const el = menu.current;
    if (!el || !canAnimate()) return;
    const hidden = { transform: "translateY(-6px) scale(0.86)", opacity: 0 };
    const shown = { transform: "none", opacity: 1 };
    if (open) el.animate([hidden, shown], { duration: MOTION.ms.menuIn, easing: MOTION.ease.out });
    else if (presence.exiting) {
      const a = el.animate([shown, hidden], {
        duration: MOTION.ms.menuOut,
        easing: MOTION.ease.in,
        fill: "forwards",
      });
      a.onfinish = presence.finish;
      a.oncancel = presence.finish;
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, presence.exiting]);

  const goSettings = () => {
    setOpen(false);
    window.location.hash = "#/settings";
  };

  return (
    <div ref={box} className="relative">
      <button
        ref={trigger}
        id={avatarId}
        type="button"
        aria-haspopup="menu"
        aria-expanded={open}
        // The name must contain the letters shown on the button (WCAG 2.5.3).
        aria-label={profile.displayName && label ? `Account menu, ${label}` : "Account menu"}
        onClick={() => setOpen((v) => !v)}
        className={`rounded-full p-0.5 outline-offset-2 lv-t-spring transition-[transform,box-shadow] hover:opacity-90 ${
          zoomed ? "scale-110 shadow-[0_0_0_2px_var(--lv-accent,currentColor)]" : ""
        }`}
      >
        <Avatar initials={label} color={color} size={36} />
      </button>
      {presence.render && (
        <div
          ref={menu}
          data-origin-from={avatarId}
          role="menu"
          aria-label="Account"
          className={`lv-card lv-card-raised absolute right-0 top-full z-30 mt-2 w-[min(18rem,calc(100vw-2rem))] origin-top-right p-2 ${open ? "" : "pointer-events-none"}`}
        >
          <div className="flex items-center gap-3 px-3 py-2.5">
            <Avatar initials={label} color={color} size={44} />
            <div className="min-w-0">
              <p className="m-0 truncate font-semibold">{profile.displayName || "Your account"}</p>
              <p className="m-0 truncate text-sm text-muted">{email}</p>
            </div>
          </div>
          <div role="separator" className="my-1 border-t border-line" />
          <Item onClick={goSettings}>Settings</Item>
          <Item
            onClick={() => {
              setOpen(false);
              openGuide();
            }}
          >
            User guide
          </Item>
          <div role="separator" className="my-1 border-t border-line" />
          <Item
            danger
            disabled={out.leaving}
            onClick={() => {
              setOpen(false);
              out.signOut();
            }}
          >
            {out.leaving ? "Signing out…" : "Sign out"}
          </Item>
        </div>
      )}
      {out.dialog}
    </div>
  );
}
