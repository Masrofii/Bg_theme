import { NavLink } from "react-router-dom";
import { useStudio } from "../../state/studio";
import { cx } from "../../lib/utils";
import { Icon } from "../ui/Icon";
import { Tip } from "../ui/Feedback";
import { navGroups, primaryNav, type NavItem } from "./nav";

function Item({ item, collapsed, badge }: { item: NavItem; collapsed: boolean; badge?: number }) {
  const link = (
    <NavLink
      to={item.to}
      end={item.to === "/"}
      aria-label={collapsed ? item.label : undefined}
      className={({ isActive }) =>
        cx(
          "focus-ring group relative flex h-[34px] items-center rounded transition-colors duration-100",
          collapsed ? "mx-2 justify-center px-0" : "mx-2 gap-3 px-3",
          isActive
            ? "bg-surface-high/75 text-primary shadow-[inset_0_0_0_1px_rgba(60,73,76,0.45)]"
            : "text-on-surface-variant/80 hover:bg-surface-high/45 hover:text-on-surface",
        )
      }
    >
      {({ isActive }) => (
        <>
          {isActive && <span className="absolute bottom-1.5 left-0 top-1.5 w-[2px] rounded-r bg-primary shadow-[0_0_10px_rgba(34,211,238,0.7)]" />}
          <Icon name={item.icon} size={18} filled={isActive} className={cx("shrink-0", isActive ? "text-primary" : "text-outline group-hover:text-on-surface-variant")} />
          {!collapsed && (
            <>
              <span className="min-w-0 flex-1 truncate text-[13px] font-medium tracking-[0.01em]">{item.label}</span>
              {typeof badge === "number" && badge > 0 && (
                <span className="flex h-[15px] min-w-[15px] items-center justify-center rounded-[3px] bg-primary-container px-1 font-mono text-[9px] font-semibold leading-none text-[#002129]">
                  {badge > 9 ? "9+" : badge}
                </span>
              )}
            </>
          )}
          {collapsed && typeof badge === "number" && badge > 0 && (
            <span className="absolute right-2 top-2 h-1.5 w-1.5 rounded-full bg-primary-container" />
          )}
        </>
      )}
    </NavLink>
  );
  return collapsed ? (
    <Tip label={item.label} side="right">
      {link}
    </Tip>
  ) : (
    link
  );
}

export function Sidebar({ collapsed, onToggle }: { collapsed: boolean; onToggle: () => void }) {
  const data = useStudio((state) => state.data);
  const badge = data?.status.queueActive ?? 0;

  return (
    <aside
      className={cx(
        "relative z-30 flex shrink-0 flex-col border-r border-outline-variant/55 bg-surface-low/80 transition-[width] duration-180 ease-fluent",
        collapsed ? "w-sidebar-collapsed" : "w-sidebar",
      )}
    >
      <nav aria-label="Primary navigation" className="scroll-area flex flex-1 flex-col gap-1 overflow-y-auto px-0 py-2">
        <Item item={primaryNav} collapsed={collapsed} />
        {navGroups.map((group) => (
          <div key={group.label}>
            {collapsed ? (
              <div className="mx-4 my-2 h-px bg-outline-variant/40" role="presentation" />
            ) : (
              <p className="label-caps px-4 pb-1 pt-3">{group.label}</p>
            )}
            <div className="space-y-1">
              {group.items.map((item) => (
                <Item key={item.to} item={item} collapsed={collapsed} badge={item.badge === "downloads" ? badge : undefined} />
              ))}
            </div>
          </div>
        ))}
      </nav>

      <div className="border-t border-outline-variant/50 px-0 py-2">
        {!collapsed && (
          <div className="mx-3 mb-2 rounded-sm border border-outline-variant/40 bg-surface-lowest/50 px-2 py-1.5">
            <div className="flex items-center justify-between">
              <span className="font-mono text-[9px] uppercase tracking-[0.1em] text-outline">Engine</span>
              <span className="flex items-center gap-1 font-mono text-[9px] text-on-surface-variant/80">
                <span className={cx("h-1 w-1 rounded-full", data ? "bg-success" : "bg-[#FF6B6B]")} />
                {data ? "Local" : "Offline"}
              </span>
            </div>
            <p className="mt-1 truncate font-mono text-[9px] text-outline/70" title={data?.status.root}>
              {data?.status.os ?? "Windows"} · {data?.status.arch ?? "x64"}
            </p>
          </div>
        )}
        <NavLink
          to="/settings"
          aria-label={collapsed ? "Settings" : undefined}
          className={({ isActive }) =>
            cx(
              "focus-ring mx-2 flex h-[34px] items-center rounded transition-colors duration-100",
              collapsed ? "justify-center" : "gap-3 px-3",
              isActive ? "bg-surface-high/75 text-primary" : "text-on-surface-variant/80 hover:bg-surface-high/45 hover:text-on-surface",
            )
          }
        >
          {({ isActive }) => (
            <>
              <Icon name="settings" size={18} filled={isActive} className={isActive ? "text-primary" : "text-outline"} />
              {!collapsed && <span className="text-[13px] font-medium">Settings</span>}
            </>
          )}
        </NavLink>
        <button
          type="button"
          onClick={onToggle}
          aria-label={collapsed ? "Expand sidebar" : "Collapse sidebar"}
          title={collapsed ? "Expand sidebar" : "Collapse sidebar"}
          className={cx(
            "focus-ring mx-2 mt-0.5 flex h-[34px] items-center rounded text-on-surface-variant/70 transition-colors duration-100 hover:bg-surface-high/45 hover:text-on-surface",
            collapsed ? "w-[calc(100%-16px)] justify-center" : "w-[calc(100%-16px)] gap-3 px-3",
          )}
        >
          <Icon name={collapsed ? "keyboard_double_arrow_right" : "keyboard_double_arrow_left"} size={18} className="text-outline" />
          {!collapsed && <span className="text-[13px] font-medium">Collapse</span>}
        </button>
      </div>
    </aside>
  );
}
