import { create } from 'zustand';

type ThemeName = 'blue' | 'aqua' | 'purple' | 'green' | 'cyan' | 'orange';

/** 左侧菜单背景色预设（默认白与原本的 bg-white 一致） */
export const SIDEBAR_PRESETS = [
  { label: '默认白', color: '#ffffff' },
  { label: '浅灰', color: '#f5f7fa' },
  { label: '深蓝', color: '#1e293b' },
  { label: '墨黑', color: '#111827' },
  { label: '深绿', color: '#14532d' },
  { label: '深紫', color: '#3b0764' },
] as const;

export const DEFAULT_SIDEBAR_COLOR = '#ffffff';

interface ThemeState {
  /** 当前主题名 */
  theme: ThemeName;
  /** 侧边栏是否折叠 */
  sidebarCollapsed: boolean;
  /** 卡片是否带边框模式 */
  cardBordered: boolean;
  /** 左侧菜单背景色（hex） */
  sidebarColor: string;
  /** 设置主题 */
  setTheme: (theme: ThemeName) => void;
  /** 切换侧边栏折叠 */
  toggleSidebar: () => void;
  /** 切换卡片边框 */
  toggleCardBorder: () => void;
  /** 设置左侧菜单颜色 */
  setSidebarColor: (color: string) => void;
}

/** 主题对应的 data-theme 属性值 */
export const THEME_ATTR_MAP: Record<ThemeName, string> = {
  blue: 'blue',
  aqua: 'aqua',
  purple: 'purple',
  green: 'green',
  cyan: 'cyan',
  orange: 'orange',
};

const STORAGE_KEY = 'cztsy_theme';

export const useThemeStore = create<ThemeState>((set, get) => {
  // 初始化时从 localStorage 恢复
  const saved = typeof window !== 'undefined' ? localStorage.getItem(STORAGE_KEY) : null;
  let initial: {
    theme?: ThemeName;
    sidebarCollapsed?: boolean;
    cardBordered?: boolean;
    sidebarColor?: string;
  } = {};
  if (saved) {
    try {
      initial = JSON.parse(saved);
    } catch {
      initial = {};
    }
  }

  const theme: ThemeName = initial.theme ?? 'blue';
  // 旧缓存里没有 sidebarColor，回落到默认白
  const sidebarColor = initial.sidebarColor || DEFAULT_SIDEBAR_COLOR;

  // 应用主题到 DOM
  if (typeof document !== 'undefined') {
    document.documentElement.setAttribute('data-theme', THEME_ATTR_MAP[theme]);
  }

  return {
    theme,
    sidebarCollapsed: initial.sidebarCollapsed ?? false,
    cardBordered: initial.cardBordered ?? false,
    sidebarColor,
    setTheme: (next: ThemeName) => {
      document.documentElement.setAttribute('data-theme', THEME_ATTR_MAP[next]);
      const state = { ...get(), theme: next };
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
      set({ theme: next });
    },
    toggleSidebar: () => {
      const state = { ...get(), sidebarCollapsed: !get().sidebarCollapsed };
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
      set({ sidebarCollapsed: state.sidebarCollapsed });
    },
    toggleCardBorder: () => {
      const state = { ...get(), cardBordered: !get().cardBordered };
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
      set({ cardBordered: state.cardBordered });
    },
    setSidebarColor: (color: string) => {
      const state = { ...get(), sidebarColor: color };
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
      set({ sidebarColor: color });
    },
  };
});
