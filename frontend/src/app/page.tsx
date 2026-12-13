import { redirect } from 'next/navigation';

/**
 * 根路径 - 重定向到工作台
 */
export default function Home() {
  redirect('/dashboard');
}
