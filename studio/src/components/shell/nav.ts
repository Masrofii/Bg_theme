export interface NavItem {
  to: string;
  label: string;
  icon: string;
  keywords?: string[];
  badge?: "downloads";
}

export interface NavGroup {
  label: string;
  items: NavItem[];
}

export const primaryNav: NavItem = { to: "/", label: "Home", icon: "space_dashboard", keywords: ["live desktop", "dashboard", "overview"] };

export const navGroups: NavGroup[] = [
  {
    label: "Wallpapers",
    items: [
      { to: "/discover", label: "Discover", icon: "explore", keywords: ["catalog", "featured", "wallpapers"] },
      { to: "/wallpapers", label: "Wallpaper Library", icon: "photo_library", keywords: ["library", "videos", "photos"] },
    ],
  },
  {
    label: "Studios",
    items: [
      { to: "/theme", label: "Theme Studio", icon: "palette", keywords: ["colors", "palette", "accent"] },
      { to: "/taskbar", label: "Taskbar Studio", icon: "view_agenda", keywords: ["translucenttb", "taskbar"] },
      { to: "/start", label: "Start Menu Studio", icon: "grid_view", keywords: ["start", "pinned", "layout"] },
      { to: "/widgets", label: "Widget Studio", icon: "widgets", keywords: ["rainmeter", "widgets", "clock"] },
      { to: "/cursor", label: "Cursor Studio", icon: "arrow_selector_tool", keywords: ["cursor", "pointer", "pixel"] },
      { to: "/crosshair", label: "Crosshair Studio", icon: "gps_fixed", keywords: ["crosshair", "overlay", "reticle"] },
    ],
  },
  {
    label: "Ecosystem",
    items: [
      { to: "/marketplace", label: "Marketplace", icon: "storefront", keywords: ["packs", "bundle", "local"] },
      { to: "/profiles", label: "Profiles", icon: "layers", keywords: ["snapshot", "export", "import"] },
      { to: "/downloads", label: "Downloads", icon: "download", keywords: ["queue", "build", "video"], badge: "downloads" },
    ],
  },
];

export const allRoutes: NavItem[] = [
  primaryNav,
  ...navGroups.flatMap((group) => group.items),
  { to: "/settings", label: "Settings", icon: "settings", keywords: ["diagnostics", "integrations", "storage"] },
  { to: "/setup", label: "Setup Wizard", icon: "fact_check", keywords: ["dependencies", "install", "check"] },
];
