'use client';

import React, { useState, useEffect, useRef } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Modal } from '@/components/ui/Modal';
import { businessApi, FollowUpRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { ArrowLeft, Phone, Play, Pause } from 'lucide-react';

/** 跟进状态（1=初步接触 2=待跟进 3=跟进中 4=意向客户 5=失败 6=完成跟进） */
const FOLLOW_STATUS: Record<number, { label: string; cls: string }> = {
  1: { label: '初步接触', cls: 'bg-info-50 text-info' },
  2: { label: '待跟进', cls: 'bg-warning-50 text-warning' },
  3: { label: '跟进中', cls: 'bg-primary-50 text-primary' },
  4: { label: '意向客户', cls: 'bg-purple-50 text-purple' },
  5: { label: '失败', cls: 'bg-danger-50 text-danger' },
  6: { label: '完成跟进', cls: 'bg-success-50 text-success' },
};

export default function BusinessFollowUpDetailPage() {
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  const [row, setRow] = useState<FollowUpRow | null>(null);
  const [loading, setLoading] = useState(true);
  // 返回列表时携带进入时的分页/筛选参数
  const [backHref, setBackHref] = useState('/business/followups');
  // 图片预览 / 语音播放
  const [previewImg, setPreviewImg] = useState<string | null>(null);
  const [playingId, setPlayingId] = useState<number | null>(null);
  const audioRef = useRef<HTMLAudioElement | null>(null);

  useEffect(() => {
    const qs = window.location.search;
    setBackHref('/business/followups' + qs);
  }, []);

  // 点击语音：播放/暂停，同一时间只播放一条
  const toggleVoice = (contentId: number, path: string) => {
    if (playingId === contentId) {
      audioRef.current?.pause();
      audioRef.current = null;
      setPlayingId(null);
      return;
    }
    audioRef.current?.pause();
    const audio = new Audio(path);
    audio.onended = () => {
      audioRef.current = null;
      setPlayingId(null);
    };
    audioRef.current = audio;
    setPlayingId(contentId);
    audio.play().catch(() => {
      audioRef.current = null;
      setPlayingId(null);
    });
  };

  useEffect(() => () => { audioRef.current?.pause(); }, []);

  useEffect(() => {
    (async () => {
      try {
        setRow(await businessApi.followUp(id));
      } catch { /* ignore */ } finally {
        setLoading(false);
      }
    })();
  }, [id]);

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!row) {
    return <div className="py-20 text-center text-body text-grey-400">跟进记录不存在</div>;
  }

  const badge = FOLLOW_STATUS[row.followStatus] || { label: String(row.followStatus), cls: 'bg-grey-100 text-grey-600' };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">
              跟进详情 <span className="text-caption text-grey-400 font-normal">#{row.id}</span>
            </h2>
            <p className="text-body text-grey-400 mt-1">{row.content || '-'}</p>
          </div>
        </div>
        <span className={`inline-flex items-center px-2.5 py-1 rounded-full text-caption font-medium ${badge.cls}`}>{badge.label}</span>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
            <div>
              <p className="text-caption text-grey-400 mb-1">客户</p>
              <p className="text-body text-text-primary">
                {row.customerId ? (
                  <Link href={`/business/customers/${row.customerId}`} className="text-primary hover:underline">{row.customerName || '-'}</Link>
                ) : <span>{row.customerName || '-'}</span>}
              </p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">联系人</p>
              <p className="text-body text-text-primary">
                {row.contact || '-'}
                {row.contactMobile && <span className="text-caption text-grey-400 ml-1 flex items-center gap-0.5"><Phone size={11} />{row.contactMobile}</span>}
              </p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">跟进金额</p>
              <p className="text-body text-text-primary font-medium">¥{(row.contactAmount ?? 0).toLocaleString()}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">跟进人</p>
              <p className="text-body text-text-primary">{row.handler || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">下次跟进</p>
              <p className="text-body text-text-primary">{row.upFollowTime ? formatDate(row.upFollowTime, 'datetime') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-grey-500">{row.createTime ? formatDate(row.createTime, 'datetime') : '-'}</p>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 跟进内容时间线 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">跟进记录</h3>
          {!row.followContentList?.length ? (
            <p className="text-body text-grey-400 py-6 text-center">暂无跟进内容</p>
          ) : (
            <div className="space-y-4">
              {row.followContentList.map(c => (
                <div key={c.id} className="flex gap-3">
                  <div className="w-2 h-2 rounded-full bg-primary mt-1.5 flex-shrink-0" />
                  <div className="flex-1">
                    <p className="text-body text-text-primary">{c.followDesc || '-'}</p>
                    <div className="flex items-center gap-3 mt-1 text-caption text-grey-400">
                      <span>{c.userNickname || '-'}</span>
                      <span>{c.createTime ? formatDate(c.createTime, 'datetime') : '-'}</span>
                    </div>
                    {c.nextFollowTime && (
                      <p className="text-caption text-primary mt-1">
                        📅 下次跟进：{formatDate(c.nextFollowTime, 'datetime')}{c.nextFollowDesc ? ` · ${c.nextFollowDesc}` : ''}
                      </p>
                    )}
                    {/* 图片（单击放大） */}
                    {c.images && c.images.length > 0 && (
                      <div className="flex flex-wrap gap-2 mt-2">
                        {c.images.map(img => (
                          <button
                            key={img.id}
                            onClick={() => setPreviewImg(img.imagePath)}
                            className="w-16 h-16 rounded-lg overflow-hidden border border-border-color hover:opacity-80 transition-opacity"
                            title="点击放大"
                          >
                            {/* eslint-disable-next-line @next/next/no-img-element */}
                            <img src={img.imagePath} alt="跟进图片" className="w-full h-full object-cover" loading="lazy" />
                          </button>
                        ))}
                      </div>
                    )}
                    {/* 语音（单击播放/暂停） */}
                    {c.voices && c.voices.length > 0 && (
                      <div className="flex flex-wrap gap-2 mt-2">
                        {c.voices.map(v => {
                          const playing = playingId === v.id;
                          return (
                            <button
                              key={v.id}
                              onClick={() => toggleVoice(v.id, v.voicePath)}
                              className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-caption font-medium transition-colors ${playing ? 'bg-primary text-white' : 'bg-primary-50 text-primary hover:bg-primary-100'}`}
                            >
                              {playing ? <Pause size={14} /> : <Play size={14} />}
                              {playing ? '播放中' : '播放语音'}
                              {v.voiceDuration > 0 && <span className="opacity-70">{v.voiceDuration}s</span>}
                            </button>
                          );
                        })}
                      </div>
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>
      {/* 图片预览弹窗 */}
      <Modal open={!!previewImg} onClose={() => setPreviewImg(null)} title="图片预览" width="max-w-3xl">
        {previewImg && (
          <div className="flex justify-center">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={previewImg} alt="跟进图片预览" className="max-h-[70vh] rounded-lg object-contain" />
          </div>
        )}
      </Modal>
    </div>
  );
}
