import { clsx, type ClassValue } from 'clsx';
import type { MenuItem } from '@/types/menu';

/** 合并 Tailwind 类名 */
export function cn(...inputs: ClassValue[]) {
  return clsx(inputs);
}

/**
 * 仅超级管理员（S）可见的菜单 id 集合
 * 207=租户管理，208=文件存储（改一下全站上传目标，所以不给租户管理员），
 * 209=文件管理（能物理删除全平台共用的对象，同样只给 S）
 */
export const SUPER_ADMIN_ONLY_MENU_IDS = new Set<number>([207, 208, 209]);

/**
 * 递归过滤菜单树：移除指定 id 的节点（含其子树）
 * 用于非超级管理员隐藏平台级菜单
 */
export function filterMenuTree(nodes: MenuItem[], hiddenIds: Set<number>): MenuItem[] {
  const result: MenuItem[] = [];
  for (const node of nodes) {
    if (hiddenIds.has(node.id)) continue;
    result.push({
      ...node,
      children: node.children ? filterMenuTree(node.children, hiddenIds) : undefined,
    });
  }
  return result;
}

/** 从 JWT 中解析 payload（不验证签名） */
export function parseJwt(token: string): Record<string, unknown> | null {
  try {
    const base64Url = token.split('.')[1];
    const base64 = base64Url.replace(/-/g, '+').replace(/_/g, '/');
    const jsonPayload = decodeURIComponent(
      atob(base64)
        .split('')
        .map((c) => '%' + ('00' + c.charCodeAt(0).toString(16)).slice(-2))
        .join('')
    );
    return JSON.parse(jsonPayload);
  } catch {
    return null;
  }
}

/** 格式化日期 */
export function formatDate(date: string | Date, format: 'date' | 'datetime' = 'datetime'): string {
  const d = new Date(date);
  const year = d.getFullYear();
  const month = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  if (format === 'date') return `${year}-${month}-${day}`;
  const hour = String(d.getHours()).padStart(2, '0');
  const min = String(d.getMinutes()).padStart(2, '0');
  return `${year}-${month}-${day} ${hour}:${min}`;
}

/** 延迟函数 */
export function sleep(ms: number): Promise<void> {
  return new Promise(resolve => setTimeout(resolve, ms));
}

/**
 * 金额转人民币中文大写（与合同/收款页口径一致）
 * 例：410465.08 → 肆拾壹万零肆佰陆拾伍元零捌分；5000000 → 伍佰万元整
 */
export function amountToChinese(amount: number | null | undefined): string {
  if (amount === null || amount === undefined || Number.isNaN(amount)) return '';
  const negative = amount < 0;
  const cents = Math.round(Math.abs(amount) * 100);
  if (cents === 0) return '零元整';

  const digits = ['零', '壹', '贰', '叁', '肆', '伍', '陆', '柒', '捌', '玖'];
  const intUnits = ['', '拾', '佰', '仟'];
  const sectionUnits = ['', '万', '亿', '万亿'];
  const integer = Math.floor(cents / 100);
  const jiao = Math.floor(cents / 10) % 10;
  const fen = cents % 10;

  /** 四位一组转中文（不含组单位） */
  const sectionToChinese = (section: number): string => {
    const str = String(section).padStart(4, '0');
    let text = '';
    let zero = false;
    for (let i = 0; i < str.length; i++) {
      const d = Number(str[i]);
      if (d === 0) {
        if (text) zero = true;
      } else {
        if (zero) text += '零';
        text += digits[d] + intUnits[str.length - 1 - i];
        zero = false;
      }
    }
    return text;
  };

  // 按四位分组，从高位到低位拼接，组间按需补零
  const groups = String(integer).padStart(Math.ceil(String(integer).length / 4) * 4, '0').match(/.{4}/g) || [];
  let intText = '';
  let pendingZero = false;
  groups.forEach((group, i) => {
    const section = Number(group);
    const unit = sectionUnits[groups.length - 1 - i] || '';
    if (section === 0) {
      if (intText) pendingZero = true;
      return;
    }
    if (pendingZero || (intText && section < 1000)) intText += '零';
    intText += sectionToChinese(section) + unit;
    pendingZero = false;
  });

  const decimalText = jiao === 0 && fen === 0
    ? '整'
    : jiao === 0
      ? `零${digits[fen]}分`
      : fen === 0
        ? `${digits[jiao]}角整`
        : `${digits[jiao]}角${digits[fen]}分`;

  return `${negative ? '负' : ''}${intText || '零'}元${decimalText}`;
}

/** 解析兴趣爱好/标签字段：兼容 JSON 数组（["打球","喝茶"]）与逗号/顿号/空格分隔两种存储格式 */
export function parseTagField(s: string): string[] {
  const t = s.trim();
  if (!t) return [];
  try {
    const arr = JSON.parse(t);
    if (Array.isArray(arr)) return arr.map(x => String(x).trim()).filter(Boolean);
  } catch { /* 非 JSON 数组，按分隔符拆分 */ }
  return t.split(/[,，、\s]+/).map(x => x.trim()).filter(Boolean);
}

/** 生日信息：兼容 2004-12-12 与 12-16 两种格式，返回月日展示与距下一个生日天数（0=今天生日，跨年自动处理）；无效返回 null */
export function birthdayInfo(s: string | undefined | null): { mmdd: string; days: number } | null {
  if (!s) return null;
  const m = s.trim().match(/^(\d{4}-)?(\d{1,2})-(\d{1,2})/);
  if (!m) return null;
  const month = Number(m[2]);
  const day = Number(m[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  let next = new Date(now.getFullYear(), month - 1, day);
  if (next.getTime() < today.getTime()) next = new Date(now.getFullYear() + 1, month - 1, day);
  const days = Math.round((next.getTime() - today.getTime()) / 86400000);
  return { mmdd: `${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`, days };
}
