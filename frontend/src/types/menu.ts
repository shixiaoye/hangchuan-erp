export interface MenuItem {
  id: number;
  parentId: number;
  title: string;
  icon?: string;
  path?: string;
  component?: string;
  sort: number;
  visible: boolean;
  status: string;
  perms?: string;
  type: string; // M=目录 C=菜单 F=按钮
  isFrame?: string; // 0=内部 1=外链
  isCache?: string; // 0=缓存 1=不缓存
  remark?: string;
  roles?: string[];
  children?: MenuItem[];
}

/** Lucide 图标名称常量（工作台 + 系统管理） */
export const ICON_KEYS = [
  'LayoutDashboard', 'Settings', 'Users', 'Shield',
  'Menu', 'Building2', 'Briefcase', 'Sliders',
] as const;

export type IconKey = typeof ICON_KEYS[number];

export interface TreeNode {
  id: number;
  label: string;
  children?: TreeNode[];
}
