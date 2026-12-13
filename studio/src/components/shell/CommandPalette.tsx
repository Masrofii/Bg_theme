import { useEffect, useMemo, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { AnimatePresence, motion } from "motion/react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../../state/studio";
import { allRoutes } from "./nav";
import { Icon } from "../ui/Icon";
import { cx } from "../../lib/utils";
import { Kbd } from "../ui/Feedback";

interface Command {
  id: string;
  label: string;
  hint: string;
  icon: string;
  group: "Pages" | "Actions";
  keywords?: string[];
  run: () => void;
}

export function CommandPalette() {
  const open = useStudio((state) => state.commandOpen);
  const setOpen = useStudio((state) => state.setCommandOpen);
  const refresh = useStudio((state) => state.refresh);
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const data = useStudio((state) => state.data);
  const collapsed = useStudio((state) => state.sidebarCollapsed);
  const setCollapsed = useStudio((state) => state.setSidebarCollapsed);
  const navigate = useNavigate();
  const [query, setQuery] = useState("");
  const [index, setIndex] = useState(0);
  const inputRef = useRef<HTMLInputElement>(null);
  const listRef = useRef<HTMLDivElement>(null);

  const commands = useMemo<Command[]>(() => {
    const pages = allRoutes.map((route) => ({
      id: `nav:${route.to}`,
      label: route.label,
      hint: route.to === "/" ? "Studio overview" : "Open studio page",
      icon: route.icon,
      group: "Pages" as const,
      keywords: route.keywords,
      run: () => navigate(route.to),
    }));
    const actions: Command[] = [
      {
        id: "action:refresh",
        label: "Refresh local state",
        hint: "Rescan wallpapers, cursors, widgets, and tools",
        icon: "refresh",
        group: "Actions",
        keywords: ["reload", "rescan"],
        run: () => {
          refresh();
          toast("Local state refreshed", "success");
        },
      },
      {
        id: "action:sidebar",
        label: collapsed ? "Expand sidebar" : "Collapse sidebar",
        hint: "Change the studio navigation width",
        icon: collapsed ? "keyboard_double_arrow_right" : "keyboard_double_arrow_left",
        group: "Actions",
        run: () => setCollapsed(!collapsed),
      },
      {
        id: "action:folder",
        label: "Open Teshii folder",
        hint: data?.status.root ?? "Studio data folder",
        icon: "folder_open",
        group: "Actions",
        keywords: ["explorer", "data"],
        run: () => {
          execute("open_path", { path: data?.status.root ?? "" }, { success: "Opened Studio folder" });
        },
      },
      {
        id: "action:setup",
        label: "Run setup diagnostics",
        hint: "Check WebView2, Rainmeter, Lively, and integrations",
        icon: "fact_check",
        group: "Actions",
        keywords: ["dependencies", "check", "install"],
        run: () => navigate("/setup"),
      },
    ];
    return [...pages, ...actions];
  }, [navigate, refresh, toast, collapsed, setCollapsed, execute, data?.status.root]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return commands;
    return commands.filter((command) =>
      [command.label, command.hint, ...(command.keywords ?? [])].join(" ").toLowerCase().includes(q),
    );
  }, [commands, query]);

  useEffect(() => {
    if (!open) return;
    setQuery("");
    setIndex(0);
    const timer = window.setTimeout(() => inputRef.current?.focus(), 30);
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        event.preventDefault();
        setOpen(false);
      }
    };
    document.addEventListener("keydown", onKey);
    return () => {
      window.clearTimeout(timer);
      document.removeEventListener("keydown", onKey);
    };
  }, [open, setOpen]);

  useEffect(() => {
    setIndex(0);
  }, [query]);

  useEffect(() => {
    const node = listRef.current?.querySelector<HTMLElement>(`[data-command-index="${index}"]`);
    node?.scrollIntoView({ block: "nearest" });
  }, [index]);

  const runCommand = (command: Command | undefined) => {
    if (!command) return;
    setOpen(false);
    command.run();
  };

  const onKeyDown = (event: React.KeyboardEvent) => {
    if (event.key === "ArrowDown") {
      event.preventDefault();
      setIndex((current) => (filtered.length ? (current + 1) % filtered.length : 0));
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      setIndex((current) => (filtered.length ? (current - 1 + filtered.length) % filtered.length : 0));
    } else if (event.key === "Enter") {
      event.preventDefault();
      runCommand(filtered[index]);
    }
  };

  const groups: Command["group"][] = ["Pages", "Actions"];

  return createPortal(
    <AnimatePresence>
      {open && (
        <motion.div
          className="fixed inset-0 z-[95] flex items-start justify-center px-4 pt-[12vh]"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.12 }}
        >
          <div className="absolute inset-0 bg-[#04080A]/70 backdrop-blur-sm" onClick={() => setOpen(false)} aria-hidden="true" />
          <motion.div
            role="dialog"
            aria-modal="true"
            aria-label="Command palette"
            initial={{ opacity: 0, y: -6, scale: 0.995 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -4 }}
            transition={{ duration: 0.18, ease: [0.2, 0, 0, 1] }}
            onKeyDown={onKeyDown}
            className="relative w-full max-w-[560px] overflow-hidden rounded-lg border border-outline-variant/80 bg-surface-low shadow-pop"
          >
            <div className="flex h-11 items-center gap-2.5 border-b border-outline-variant/60 px-3.5">
              <Icon name="search" size={18} className="text-primary" />
              <input
                ref={inputRef}
                value={query}
                onChange={(event) => setQuery(event.target.value)}
                placeholder="Jump to a studio or run a command"
                aria-label="Search commands"
                className="h-full min-w-0 flex-1 bg-transparent text-[13px] text-on-surface outline-none placeholder:text-outline"
              />
              <Kbd>Esc</Kbd>
            </div>
            <div ref={listRef} className="scroll-area max-h-[50vh] py-1.5">
              {filtered.length === 0 && (
                <div className="px-4 py-8 text-center">
                  <p className="text-title-sm text-on-surface">No matching command</p>
                  <p className="mt-1 text-body-sm text-outline">Try “wallpaper”, “cursor”, or “diagnostics”.</p>
                </div>
              )}
              {groups.map((group) => {
                const items = filtered.filter((command) => command.group === group);
                if (items.length === 0) return null;
                return (
                  <div key={group} className="mb-1">
                    <p className="label-caps px-3.5 pb-1 pt-2 text-[9px]">{group}</p>
                    {items.map((command) => {
                      const itemIndex = filtered.indexOf(command);
                      const active = itemIndex === index;
                      return (
                        <button
                          key={command.id}
                          type="button"
                          data-command-index={itemIndex}
                          onMouseMove={() => setIndex(itemIndex)}
                          onClick={() => runCommand(command)}
                          className={cx(
                            "flex w-full items-center gap-2.5 px-3.5 py-2 text-left transition-colors duration-75",
                            active ? "bg-primary/10" : "hover:bg-surface-high/60",
                          )}
                        >
                          <span
                            className={cx(
                              "flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border",
                              active ? "border-primary/30 bg-primary/10 text-primary" : "border-outline-variant/50 bg-surface-high/50 text-outline",
                            )}
                          >
                            <Icon name={command.icon} size={14} />
                          </span>
                          <span className="min-w-0 flex-1">
                            <span className={cx("block truncate text-[12.5px] font-medium", active ? "text-on-surface" : "text-on-surface-variant")}>{command.label}</span>
                            <span className="block truncate text-[10.5px] text-outline/80">{command.hint}</span>
                          </span>
                          {active && <Icon name="keyboard_return" size={14} className="text-primary" />}
                        </button>
                      );
                    })}
                  </div>
                );
              })}
            </div>
            <div className="flex items-center gap-3 border-t border-outline-variant/60 bg-surface-lowest/40 px-3.5 py-2 text-[10px] text-outline">
              <span className="flex items-center gap-1"><Kbd>↑</Kbd><Kbd>↓</Kbd> navigate</span>
              <span className="flex items-center gap-1"><Kbd>↵</Kbd> run</span>
              <span className="ml-auto flex items-center gap-1"><Kbd>Ctrl</Kbd><Kbd>K</Kbd> toggle</span>
            </div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>,
    document.body,
  );
}
