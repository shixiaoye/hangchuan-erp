/**
 * 登录页背景
 * 使用 public/images/bg-logo.jpeg 全幅铺满：图片主体（云+数据库展台）位于左侧，
 * 右侧为天空与天际线留白，正好承载靠右摆放的登录卡。
 * object-left 保证窗口比例窄于图片（16:9）时优先裁掉右侧天空而不是左侧主体。
 * 叠加层只保留右侧一层极淡的白色晕染：登录卡是不透明白卡，本身对比度已足够，
 * 早前的“整体压暗 + 右侧深色渐变”（右端合成遮挡达 55%）只会让照片发灰，已移除。
 */
import Image from 'next/image';

export default function AuthBackground() {
  return (
    <div className="fixed inset-0 z-0 overflow-hidden" aria-hidden>
      <Image
        src="/images/bg-logo.jpeg"
        alt=""
        fill
        priority
        sizes="100vw"
        className="object-cover object-left"
      />
      {/* 右侧极淡白色晕染（渐变方向朝左，故 from 落在右边缘）：提亮卡片所在区域，
          并让不透明白卡与背景过渡更自然，不再压暗整张图 */}
      <div className="absolute inset-0 bg-gradient-to-l from-[rgba(255,255,255,0.16)] via-[rgba(255,255,255,0.03)] to-transparent" />
    </div>
  );
}
