import { create } from 'zustand';
import { MenuItem } from '@/types/menu';
import { systemApi } from '@/lib/api';

interface MenuState {
  menus: MenuItem[];
  loading: boolean;
  error: string | null;
  /** 从后端获取菜单树 */
  fetchMenus: () => Promise<MenuItem[]>;
  /** 获取扁平化的路由路径列表 */
  getRoutePaths: () => string[];
  /** 根据路径查找菜单标题 */
  getMenuTitle: (path: string) => string;
}

export const useMenuStore = create<MenuState>((set, get) => ({
  menus: [],
  loading: false,
  error: null,

  fetchMenus: async () => {
    set({ loading: true, error: null });
    try {
      const menus = await systemApi.menus.tree();
      // 存入 localStorage 以便刷新时恢复
      localStorage.setItem('cztsy_menus', JSON.stringify(menus));
      set({ menus, loading: false });
      return menus;
    } catch (err) {
      const msg = err instanceof Error ? err.message : '加载菜单失败';
      set({ error: msg, loading: false });
      return [];
    }
  },

  getRoutePaths: () => {
    const { menus } = get();
    const paths: string[] = [];
    const walk = (items: MenuItem[]) => {
      for (const item of items) {
        if (item.path) paths.push(item.path);
        if (item.children) walk(item.children);
      }
    };
    walk(menus);
    return paths;
  },

  getMenuTitle: (path: string) => {
    const { menus } = get();
    // 最长前缀匹配：精确匹配优先，详情页（/business/intents/1）归入其所属菜单
    let best = '';
    const walk = (items: MenuItem[]) => {
      for (const item of items) {
        if (
          item.path &&
          (path === item.path || path.startsWith(item.path + '/')) &&
          item.path.length > best.length
        ) {
          best = item.title;
        }
        if (item.children) walk(item.children);
      }
    };
    walk(menus);
    return best;
  },
}));

/** 从 localStorage 恢复菜单（页面刷新时使用） */
export function hydrateMenus(): MenuItem[] {
  try {
    const stored = localStorage.getItem('cztsy_menus');
    if (stored) return JSON.parse(stored);
  } catch { /* ignore */ }
  return [];
}
