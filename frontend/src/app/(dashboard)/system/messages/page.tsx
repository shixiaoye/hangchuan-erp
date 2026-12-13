'use client';

import React, { useState, useEffect, useRef } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { DatePicker } from '@/components/ui/DatePicker';
import { systemApi, SendTaskData, AppUserItem } from '@/lib/api';
import { useAuth } from '@/hooks/useAuth';
import { Plus, Search, RotateCw, Send, Ban, Users, UserCheck, Eye } from 'lucide-react';

/** 可登录 APP 选项（与 bff_user.allowed_apps 一致；supplier 为独立供应商体系） */
const APP_OPTIONS = [
  { label: '业务端', value: 'business' },
  { label: '生产端', value: 'production' },
  { label: '采购端', value: 'purchase' },
  { label: '仓库端', value: 'warehouse' },
  { label: '供应商端', value: 'supplier' },
  { label: '管理端', value: 'admin' },
];

const SCOPE_OPTIONS = [
  { label: '全部人员', value: 'all' },
  { label: '按可登录APP', value: 'app' },
  { label: '按APP选人', value: 'users' },
];

const APP_LABEL: Record<string, string> = Object.fromEntries(APP_OPTIONS.map(o => [o.value, o.label]));

export default function MessagesPage() {
  const { user } = useAuth();
  const [tasks, setTasks] = useState<SendTaskData[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchTitle, setSearchTitle] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const searchTitleRef = useRef('');
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [formError, setFormError] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [cancelConfirm, setCancelConfirm] = useState<SendTaskData | null>(null);
  const [detailTask, setDetailTask] = useState<SendTaskData | null>(null);

  // 发送表单
  const [form, setForm] = useState({
    title: '',
    content: '',
    scope: 'all' as 'all' | 'app' | 'users',
    app: 'purchase',
    scheduleDate: '',
    scheduleTime: '',
  });
  const [appUsers, setAppUsers] = useState<AppUserItem[]>([]);
  const [checkedIds, setCheckedIds] = useState<Set<number>>(new Set());
  const [usersLoading, setUsersLoading] = useState(false);

  useEffect(() => {
    let ignore = false;
    const params: Record<string, unknown> = { pageNum, pageSize };
    if (searchTitleRef.current) params.title = searchTitleRef.current;
    systemApi.systemMessages.list(params)
      .then(res => { if (!ignore) { setTasks(res.rows || []); setTotal(res.total || 0); } })
      .catch(() => {})
      .finally(() => { if (!ignore) setLoading(false); });
    return () => { ignore = true; };
  }, [pageNum, pageSize, refreshKey]);

  const handleSearch = () => { searchTitleRef.current = searchTitle; setPageNum(1); setRefreshKey(k => k + 1); };

  /** 打开发送抽屉：日期默认当日（填时间即定时到当日；不填时间=立即发送） */
  const openSendDrawer = () => {
    const d = new Date();
    const today = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    setForm({ title: '', content: '', scope: 'all', app: 'purchase', scheduleDate: today, scheduleTime: '' });
    setCheckedIds(new Set());
    setAppUsers([]);
    setFormError('');
    setDrawerOpen(true);
  };

  /** scope/app 变化时拉取对应端用户列表 */
  const loadAppUsers = async (app: string) => {
    setUsersLoading(true);
    try {
      const list = await systemApi.systemMessages.users(app);
      setAppUsers(list || []);
      setCheckedIds(new Set());
    } catch { setAppUsers([]); } finally { setUsersLoading(false); }
  };

  const handleScopeChange = (scope: string) => {
    setForm(f => ({ ...f, scope: scope as 'all' | 'app' | 'users' }));
    if (scope === 'users') loadAppUsers(form.app);
  };

  const handleAppChange = (app: string) => {
    setForm(f => ({ ...f, app }));
    if (form.scope === 'users') loadAppUsers(app);
  };

  const toggleUser = (id: number) => {
    setCheckedIds(prev => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!form.title.trim()) { setFormError('消息标题不能为空'); return; }
    if (!form.content.trim()) { setFormError('消息内容不能为空'); return; }
    if (form.scope !== 'all' && !form.app) { setFormError('请选择可登录APP'); return; }
    if (form.scope === 'users' && checkedIds.size === 0) { setFormError('请选择接收人'); return; }

    // 定时时间：日期+时间 组合；仅填一项视为立即发送
    let sendTime = '';
    if (form.scheduleDate && form.scheduleTime) {
      sendTime = `${form.scheduleDate}T${form.scheduleTime}`;
    }

    setSubmitting(true);
    try {
      await systemApi.systemMessages.create({
        title: form.title.trim(),
        content: form.content.trim(),
        scope: form.scope,
        app: form.scope === 'all' ? undefined : form.app,
        receiverIds: form.scope === 'users' ? Array.from(checkedIds) : undefined,
        sendTime: sendTime || undefined,
        createBy: user?.userName || '',
      });
      setDrawerOpen(false);
      setPageNum(1);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '发送失败');
    } finally { setSubmitting(false); }
  };

  const handleCancel = async (task: SendTaskData) => {
    try {
      await systemApi.systemMessages.cancel(task.id);
      setCancelConfirm(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '取消失败');
      setCancelConfirm(null);
    }
  };

  const statusBadge = (t: SendTaskData) => {
    if (t.status === '0') return <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-warning-50 text-warning">待发送</span>;
    if (t.status === '1') return <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">已发送</span>;
    return <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-400">已取消</span>;
  };

  const scopeDesc = (t: SendTaskData) => {
    if (t.scope === 'all') return '全部人员';
    const appName = APP_LABEL[t.app] || t.app || '-';
    if (t.scope === 'app') return `${appName}（全部）`;
    const ids = t.receiverIds ? t.receiverIds.split(',').filter(Boolean).length : 0;
    return `${appName}（${ids} 人）`;
  };

  /** 发送结果分两部分：1. 信息是否落库成功 2. 极光推送是否成功 */
  const sendResultDesc = (t: SendTaskData) => {
    if (t.status !== '1') return '-';
    return (
      <div className="space-y-1">
        <div className="flex items-center gap-1.5">
          <span className="text-grey-400 text-caption">信息落库</span>
          {t.storeStatus === '1'
            ? <span className="text-success text-caption">成功</span>
            : <span className="text-error text-caption">失败</span>}
        </div>
        <div className="flex items-center gap-1.5">
          <span className="text-grey-400 text-caption">极光推送</span>
          {t.pushStatus === '1'
            ? <span className="text-success text-caption">成功（{t.sentCount} 人）</span>
            : <span className="text-error text-caption" title={t.failMsg}>
                失败{t.failMsg ? `：${t.failMsg.slice(0, 40)}` : ''}
              </span>}
        </div>
      </div>
    );
  };

  /** 发送类型：有 sendTime=定时发送（显示定时时间）；无 sendTime=立即发送（显示实际发送时间） */
  const sendTypeDesc = (t: SendTaskData) => {
    if (t.sendTime) {
      return (
        <span className="inline-flex items-center gap-1.5">
          <span className="inline-flex items-center px-1.5 py-0.5 rounded-full text-caption font-medium bg-warning-50 text-warning">定时</span>
          <span className="text-body text-grey-500">{fmtTime(t.sendTime)}</span>
        </span>
      );
    }
    return (
      <span className="inline-flex items-center gap-1.5">
        <span className="inline-flex items-center px-1.5 py-0.5 rounded-full text-caption font-medium bg-info-50 text-info">立即</span>
        <span className="text-body text-grey-500">{t.sentTime ? fmtTime(t.sentTime) : '-'}</span>
      </span>
    );
  };

  const fmtTime = (s: string | null) => {
    if (!s) return '-';
    return s.replace('T', ' ').slice(0, 16);
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">系统消息</h2>
          <p className="text-body text-grey-400 mt-1">向全部人员 / 可登录APP / 指定人员发送消息（极光推送，支持定时发送）</p>
        </div>
        <Button onClick={openSendDrawer} title="发送消息"><Plus size={16} className="mr-1" />发送消息</Button>
      </div>

      {/* 搜索栏 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-56">
              <Input label="消息标题" placeholder="请输入" value={searchTitle} onChange={e => setSearchTitle(e.target.value)} />
            </div>
            <div className="flex gap-2 pb-0.5">
              <Button onClick={handleSearch} title="搜索"><Search size={15} className="mr-1" />搜索</Button>
              <Button variant="outlined" onClick={() => { setSearchTitle(''); searchTitleRef.current = ''; setPageNum(1); setRefreshKey(k => k + 1); }} title="重置"><RotateCw size={15} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 任务列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">标题</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">接收范围</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">发送类型</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">发送结果</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : tasks.length === 0 ? (
                  <tr><td colSpan={7} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : tasks.map(t => (
                  <tr key={t.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary font-medium max-w-[220px] truncate" title={t.content}>{t.title}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{scopeDesc(t)}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{fmtTime(t.createTime)}</td>
                    <td className="py-3 px-3">{sendTypeDesc(t)}</td>
                    <td className="py-3 px-3">{statusBadge(t)}</td>
                    <td className="py-3 px-3">{sendResultDesc(t)}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="查看详情"><button onClick={() => setDetailTask(t)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Eye size={15} /></button></Tooltip>
                        {t.status === '0' ? (
                          <Tooltip content="取消发送"><button onClick={() => setCancelConfirm(t)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Ban size={15} /></button></Tooltip>
                        ) : <span className="text-caption text-grey-300">-</span>}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 发送消息抽屉 */}
      <Drawer open={drawerOpen} onClose={() => setDrawerOpen(false)} title="发送系统消息"
        footer={<><Button variant="outlined" title="取消" onClick={() => setDrawerOpen(false)}>取消</Button><Button title="发送" onClick={handleSubmit} disabled={submitting}><Send size={15} className="mr-1" />{submitting ? '发送中...' : '发送'}</Button></>}>
        <div className="space-y-4">
          <Input label="消息标题" placeholder="请输入消息标题" value={form.title} onChange={e => setForm({ ...form, title: e.target.value })} />
          <div>
            <label className="block mb-1.5 text-body font-medium text-text-primary">消息内容</label>
            <textarea
              className="w-full min-h-[120px] px-3 py-2 rounded-lg border border-input-border bg-[rgba(0,0,0,0.025)] text-body text-text-primary placeholder:text-grey-300 focus:outline-none focus:ring-2 focus:ring-primary/20 focus:border-primary transition-all resize-y"
              placeholder="请输入消息内容（将推送到各端APP通知栏）"
              value={form.content}
              onChange={e => setForm({ ...form, content: e.target.value })}
            />
          </div>
          <Select label="接收范围" value={form.scope} options={SCOPE_OPTIONS} onChange={handleScopeChange} />
          {form.scope !== 'all' && (
            <Select label="可登录APP" value={form.app} options={APP_OPTIONS} onChange={handleAppChange} />
          )}

          {form.scope === 'users' && (
            <div>
              <label className="block mb-1.5 text-body font-medium text-text-primary flex items-center gap-1"><UserCheck size={13} />选择接收人（{checkedIds.size} 人）</label>
              <div className="border border-border-color rounded-lg max-h-56 overflow-y-auto">
                {usersLoading ? (
                  <div className="py-8 text-center text-body text-grey-400">加载中...</div>
                ) : appUsers.length === 0 ? (
                  <div className="py-8 text-center text-body text-grey-400">该端暂无用户</div>
                ) : (
                  <div className="divide-y divide-border-color">
                    {appUsers.map(u => {
                      const label = u.nickName || u.name || u.username || `用户${u.id}`;
                      const checked = checkedIds.has(u.id);
                      return (
                        <label key={u.id} className="flex items-center gap-2 px-3 py-2 cursor-pointer hover:bg-hover-color transition-colors">
                          <input type="checkbox" className="accent-primary w-4 h-4" checked={checked} onChange={() => toggleUser(u.id)} />
                          <span className="text-body text-text-primary">{label}</span>
                          <span className="text-caption text-grey-400 ml-auto">{u.username || `ID:${u.id}`}</span>
                        </label>
                      );
                    })}
                  </div>
                )}
              </div>
            </div>
          )}

          <div className="grid grid-cols-2 gap-3">
            <DatePicker label="定时日期" placeholder="默认当日" value={form.scheduleDate} onChange={v => setForm({ ...form, scheduleDate: v })} />
            <div>
              <label className="block mb-1.5 text-body font-medium text-text-primary">定时时间</label>
              <input
                type="time"
                className="w-full px-3 py-2.5 text-body rounded-md border border-input-border bg-[rgba(0,0,0,0.025)] text-text-primary focus:outline-none focus:ring-2 focus:ring-primary/20 focus:border-primary transition-all"
                value={form.scheduleTime}
                onChange={e => setForm({ ...form, scheduleTime: e.target.value })}
              />
            </div>
          </div>
          <div className="flex items-start gap-2 px-3 py-2.5 rounded-md bg-primary-50/60 text-caption text-grey-500">
            <Users size={14} className="mt-0.5 shrink-0 text-primary" />
            <span>全部人员=所有用户+全部供应商；按APP=该端全部用户（供应商端=全部供应商）；选人=从该端用户中勾选。定时日期默认当日，填写时间即按所选日期定时发送，不填时间则立即发送。</span>
          </div>
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 消息详情 */}
      <Modal open={detailTask !== null} onClose={() => setDetailTask(null)} title="消息详情" width="max-w-md">
        {detailTask && (
          <div className="space-y-3">
            <div>
              <div className="text-caption text-grey-400 mb-0.5">标题</div>
              <div className="text-body text-text-primary font-medium">{detailTask.title}</div>
            </div>
            <div>
              <div className="text-caption text-grey-400 mb-0.5">内容</div>
              <div className="text-body text-text-primary whitespace-pre-wrap break-words bg-[rgba(0,0,0,0.025)] rounded-md px-3 py-2">{detailTask.content}</div>
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <div className="text-caption text-grey-400 mb-0.5">接收范围</div>
                <div className="text-body text-text-primary">{scopeDesc(detailTask)}</div>
              </div>
              <div>
                <div className="text-caption text-grey-400 mb-0.5">状态</div>
                <div>{statusBadge(detailTask)}</div>
              </div>
              <div>
                <div className="text-caption text-grey-400 mb-0.5">发送时间</div>
                <div className="text-body text-text-primary">{detailTask.sendTime ? fmtTime(detailTask.sendTime) : '立即发送'}</div>
              </div>
              <div>
                <div className="text-caption text-grey-400 mb-0.5">实际发送</div>
                <div className="text-body text-text-primary">{detailTask.sentTime ? fmtTime(detailTask.sentTime) : '-'}</div>
              </div>
              <div>
                <div className="text-caption text-grey-400 mb-0.5">创建人</div>
                <div className="text-body text-text-primary">{detailTask.createBy || '-'}</div>
              </div>
              <div>
                <div className="text-caption text-grey-400 mb-0.5">创建时间</div>
                <div className="text-body text-text-primary">{fmtTime(detailTask.createTime)}</div>
              </div>
            </div>
            {detailTask.status === '1' && (
              <div>
                <div className="text-caption text-grey-400 mb-0.5">发送结果</div>
                <div className="grid grid-cols-2 gap-3">
                  <div>
                    <div className="text-caption text-grey-400 mb-0.5">信息落库</div>
                    {detailTask.storeStatus === '1'
                      ? <div className="text-body text-success">成功</div>
                      : <div className="text-body text-error">失败</div>}
                  </div>
                  <div>
                    <div className="text-caption text-grey-400 mb-0.5">极光推送</div>
                    {detailTask.pushStatus === '1'
                      ? <div className="text-body text-success">成功（{detailTask.sentCount} 人）</div>
                      : <div className="text-body text-error break-words">失败{detailTask.failMsg ? `：${detailTask.failMsg}` : ''}</div>}
                  </div>
                </div>
              </div>
            )}
          </div>
        )}
      </Modal>

      {/* 取消确认 */}
      <Modal open={cancelConfirm !== null} onClose={() => setCancelConfirm(null)} title="取消发送" width="max-w-sm"
        footer={<><Button variant="outlined" title="取消" onClick={() => setCancelConfirm(null)}>取消</Button><Button variant="error" title="确认取消" onClick={() => cancelConfirm && handleCancel(cancelConfirm)}>确认取消</Button></>}>
        <p className="text-body text-text-primary">确定要取消消息「{cancelConfirm?.title}」的发送吗？已发送的消息无法取消。</p>
      </Modal>
    </div>
  );
}
