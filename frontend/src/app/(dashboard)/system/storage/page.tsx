'use client';

import React, { useState, useEffect, useCallback } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Drawer } from '@/components/ui/Drawer';
import { Modal } from '@/components/ui/Modal';
import { Tooltip } from '@/components/ui/Tooltip';
import { storageApi, StorageConfigRow, StorageConfigPayload } from '@/lib/api';
import { usePermission } from '@/hooks/usePermission';
import { formatDate } from '@/lib/utils';
import { Plus, Edit3, Trash2, CheckCircle2, Link2, Loader2, Server } from 'lucide-react';

/** 厂商中文名单：映射表里没有的原样显示（后端新增厂商时页面不至于空白） */
const PROVIDER_LABELS: Record<string, string> = {
  'aliyun-oss': '阿里云 OSS',
  'huawei-obs': '华为云 OBS',
  minio: 'MinIO / S3 兼容',
};

const emptyForm = (): StorageConfigPayload => ({
  provider: 'minio',
  endpoint: '',
  bucket: '',
  bucketUrl: '',
  accessKey: '',
  accessSecret: '',
  region: '',
  remark: '',
});

export default function StorageConfigPage() {
  const { can } = usePermission();
  const editable = can('system:storage:edit');

  const [rows, setRows] = useState<StorageConfigRow[]>([]);
  const [providers, setProviders] = useState<string[]>([]);
  const [loading, setLoading] = useState(false);
  const [pageError, setPageError] = useState('');

  const [drawerOpen, setDrawerOpen] = useState(false);
  const [editing, setEditing] = useState<StorageConfigRow | null>(null);
  const [form, setForm] = useState<StorageConfigPayload>(emptyForm());
  const [formError, setFormError] = useState('');
  const [saving, setSaving] = useState(false);
  const [testing, setTesting] = useState(false);
  // 测试结果分「通了」和「不通/有警告」两档：后端把不可读但已保存的情况作为 warning 文案返回
  const [testResult, setTestResult] = useState<{ ok: boolean; msg: string } | null>(null);

  const [enableTarget, setEnableTarget] = useState<StorageConfigRow | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<StorageConfigRow | null>(null);
  const [busyId, setBusyId] = useState<number | null>(null);

  const fetchList = useCallback(async () => {
    setLoading(true);
    setPageError('');
    try {
      const list = await storageApi.list();
      setRows(list || []);
    } catch (err: unknown) {
      // 非超管手输 URL 进来时后端返 403，这里把原因显示出来，不给一张空白表
      setPageError((err as { message?: string })?.message || '读取存储配置失败');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 进页就拉列表，与本仓其余列表页取数写法一致
    void fetchList();
    storageApi.providers().then(res => setProviders(res?.providers || [])).catch(() => setProviders([]));
  }, [fetchList]);

  const openCreate = () => {
    setEditing(null);
    setForm(emptyForm());
    setFormError('');
    setTestResult(null);
    setDrawerOpen(true);
  };

  const openEdit = (row: StorageConfigRow) => {
    setEditing(row);
    setForm({
      provider: row.provider,
      endpoint: row.endpoint,
      bucket: row.bucket,
      bucketUrl: row.bucketUrl,
      accessKey: row.accessKey,
      accessSecret: '', // 密钥不回传，留空即沿用库里那把
      region: row.region,
      remark: row.remark || '',
    });
    setFormError('');
    setTestResult(null);
    setDrawerOpen(true);
  };

  const payload = (): StorageConfigPayload => ({ ...form, provider: form.provider.trim() });

  const validate = (): string => {
    if (!form.provider) return '请选择存储厂商';
    if (!form.endpoint.trim()) return 'Endpoint 不能为空（写入地址，如 http://127.0.0.1:9000）';
    if (!form.bucket.trim()) return '桶名不能为空';
    return '';
  };

  const handleTest = async () => {
    const msg = validate();
    if (msg) { setFormError(msg); return; }
    setTesting(true);
    setTestResult(null);
    setFormError('');
    try {
      const res = await storageApi.test(payload(), editing?.id);
      setTestResult({ ok: true, msg: res?.message || '连接正常' });
    } catch (err: unknown) {
      setTestResult({ ok: false, msg: (err as { message?: string })?.message || '连接失败' });
    } finally {
      setTesting(false);
    }
  };

  const handleSubmit = async () => {
    const msg = validate();
    if (msg) { setFormError(msg); return; }
    if (!editing && !form.accessSecret.trim()) {
      setFormError('新增配置必须填写 Access Secret');
      return;
    }
    setSaving(true);
    setFormError('');
    try {
      if (editing) {
        await storageApi.update(editing.id, payload());
      } else {
        await storageApi.create(payload());
      }
      setDrawerOpen(false);
      await fetchList();
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '保存失败');
    } finally {
      setSaving(false);
    }
  };

  const handleEnable = async () => {
    if (!enableTarget) return;
    setBusyId(enableTarget.id);
    setPageError('');
    try {
      await storageApi.enable(enableTarget.id);
      setEnableTarget(null);
      await fetchList();
    } catch (err: unknown) {
      setEnableTarget(null);
      setPageError((err as { message?: string })?.message || '启用失败');
    } finally {
      setBusyId(null);
    }
  };

  const handleDelete = async () => {
    if (!deleteTarget) return;
    setBusyId(deleteTarget.id);
    setPageError('');
    try {
      await storageApi.remove(deleteTarget.id);
      setDeleteTarget(null);
      await fetchList();
    } catch (err: unknown) {
      setDeleteTarget(null);
      setPageError((err as { message?: string })?.message || '删除失败');
    } finally {
      setBusyId(null);
    }
  };

  const providerOptions = (providers.length ? providers : Object.keys(PROVIDER_LABELS))
    .map(p => ({ label: PROVIDER_LABELS[p] || p, value: p }));

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary flex items-center gap-2"><Server size={18} className="text-primary" />文件存储</h2>
          <p className="text-body text-grey-400 mt-1">图片/附件上传到哪个桶、前端从哪个地址读，都在这里配</p>
        </div>
        {editable && (
          <Button onClick={openCreate} title="新增一套存储配置"><Plus size={16} className="mr-1" />新增配置</Button>
        )}
      </div>

      {/* 填法说明：这两个地址填错不报错，只会让图片打不开，所以把口径写在页面上 */}
      <Card>
        <CardContent>
          <div className="text-body text-grey-500 leading-6 space-y-1">
            <p><span className="text-text-primary font-medium">写入地址 Endpoint</span>：服务端往哪传对象。开发/测试填 IP（如 <code className="px-1 rounded bg-hover-color font-mono text-xs">http://127.0.0.1:9000</code>），线上填内网/回环地址即可。</p>
            <p><span className="text-text-primary font-medium">访问地址 Bucket URL</span>：浏览器和 APP 往哪读对象，<span className="text-text-primary">不含桶名</span>。开发/测试填 <code className="px-1 rounded bg-hover-color font-mono text-xs">http://127.0.0.1:9000</code>，线上填 <code className="px-1 rounded bg-hover-color font-mono text-xs">https://www.example.com</code>。</p>
            <p>协议按形态写全：IP 写 http，域名写 https（https 页面里嵌 http 地址会被浏览器按混合内容拦掉，表现为图片位空白）。保存后约 1 分钟内全站生效，无需重启服务。</p>
          </div>
        </CardContent>
      </Card>

      {pageError && (
        <div className="px-4 py-3 rounded-lg bg-error-50 text-error text-body">{pageError}</div>
      )}

      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">厂商</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">写入 Endpoint</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">桶</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">访问地址</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">密钥</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">更新时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={8} className="py-12 text-center text-body text-grey-400">暂无存储配置</td></tr>
                ) : rows.map(row => (
                  <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary whitespace-nowrap">{PROVIDER_LABELS[row.provider] || row.provider}</td>
                    <td className="py-3 px-3 text-body text-grey-500 font-mono text-xs max-w-[200px] truncate" title={row.endpoint}>{row.endpoint}</td>
                    <td className="py-3 px-3 text-body text-grey-500 font-mono text-xs">{row.bucket}</td>
                    <td className="py-3 px-3 text-body text-grey-500 font-mono text-xs max-w-[200px] truncate" title={row.bucketUrl || '（未配，回落 endpoint）'}>{row.bucketUrl || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500 font-mono text-xs whitespace-nowrap" title={row.accessKey ? `AccessKey: ${row.accessKey}` : '未配置 AccessKey'}>
                      {row.hasSecret ? row.secretMask : <span className="text-grey-300">未配置</span>}
                    </td>
                    <td className="py-3 px-3">
                      {row.enabled === '1' ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">启用中</span>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-400">备用</span>
                      )}
                    </td>
                    <td className="py-3 px-3 text-caption text-grey-400 whitespace-nowrap">{row.updateTime ? formatDate(row.updateTime) : (row.createTime ? formatDate(row.createTime) : '-')}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        {editable && row.enabled !== '1' && (
                          <Tooltip content="启用（切换全站上传目标）">
                            <button onClick={() => setEnableTarget(row)} disabled={busyId === row.id} className="p-1.5 rounded-md text-grey-400 hover:text-success hover:bg-success-50 transition-colors disabled:opacity-50">
                              {busyId === row.id ? <Loader2 size={15} className="animate-spin" /> : <CheckCircle2 size={15} />}
                            </button>
                          </Tooltip>
                        )}
                        {editable && (
                          <Tooltip content="编辑"><button onClick={() => openEdit(row)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
                        )}
                        {editable && (
                          <Tooltip content={row.enabled === '1' ? '启用中的配置不可删除' : '删除'}>
                            <button onClick={() => setDeleteTarget(row)} disabled={row.enabled === '1' || busyId === row.id} className={`p-1.5 rounded-md transition-colors ${row.enabled === '1' ? 'text-grey-200 cursor-not-allowed' : 'text-grey-400 hover:text-error hover:bg-error-50'}`}>
                              <Trash2 size={15} />
                            </button>
                          </Tooltip>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 新增/编辑抽屉 */}
      <Drawer
        open={drawerOpen}
        onClose={() => setDrawerOpen(false)}
        title={editing ? '编辑存储配置' : '新增存储配置'}
        footer={
          <>
            <Button variant="outlined" title="取消" onClick={() => setDrawerOpen(false)}>取消</Button>
            <Button variant="outlined" title="按当前填写的内容试连一次，不影响正在生效的配置" onClick={handleTest} loading={testing}>
              <Link2 size={15} className="mr-1" />测试连接
            </Button>
            <Button title="保存" onClick={handleSubmit} loading={saving}>保存</Button>
          </>
        }
      >
        <div className="space-y-4">
          <Select label="存储厂商" value={form.provider} options={providerOptions} onChange={v => setForm({ ...form, provider: v })} />
          <Input label="写入 Endpoint" placeholder="http://127.0.0.1:9000" value={form.endpoint} onChange={e => setForm({ ...form, endpoint: e.target.value })} />
          <Input label="桶名" placeholder="erppublic" value={form.bucket} onChange={e => setForm({ ...form, bucket: e.target.value })} />
          <Input label="访问地址 Bucket URL" placeholder="开发测试 http://127.0.0.1:9000；线上 https://www.example.com" value={form.bucketUrl} onChange={e => setForm({ ...form, bucketUrl: e.target.value })} />
          <Input label="Access Key" placeholder="MinIO 账号 / OSS AK" value={form.accessKey} onChange={e => setForm({ ...form, accessKey: e.target.value })} />
          <Input
            label="Access Secret"
            type="password"
            placeholder={editing ? `留空则沿用 ${editing.secretMask || '已保存的密钥'}` : '请输入密钥'}
            value={form.accessSecret}
            onChange={e => setForm({ ...form, accessSecret: e.target.value })}
          />
          <Input label="Region" placeholder="MinIO 公开读可留空；OSS 如 cn-beijing" value={form.region} onChange={e => setForm({ ...form, region: e.target.value })} />
          <Input label="备注" placeholder="如：测试机 MinIO" value={form.remark} onChange={e => setForm({ ...form, remark: e.target.value })} />

          {testResult && (
            <div className={`px-3 py-2 rounded-md text-body ${testResult.ok ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
              {testResult.msg}
            </div>
          )}
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 启用确认：这一按下去全站上传就换目标 */}
      <Modal
        open={enableTarget !== null}
        onClose={() => setEnableTarget(null)}
        title="确认切换存储配置"
        width="max-w-md"
        footer={
          <>
            <Button variant="outlined" title="取消" onClick={() => setEnableTarget(null)}>取消</Button>
            <Button title="确认启用" onClick={handleEnable}>确认启用</Button>
          </>
        }
      >
        <p className="text-body text-text-primary leading-6">
          启用后全部租户的<strong>新上传</strong>都会打到
          「{PROVIDER_LABELS[enableTarget?.provider || ''] || enableTarget?.provider} / {enableTarget?.bucket}」，
          历史文件的地址不变、仍由原存储提供读取。
        </p>
        <p className="text-body text-grey-400 mt-2">系统会先探一次桶，探不通不会切换。</p>
      </Modal>

      <Modal
        open={deleteTarget !== null}
        onClose={() => setDeleteTarget(null)}
        title="确认删除"
        width="max-w-sm"
        footer={
          <>
            <Button variant="outlined" title="取消" onClick={() => setDeleteTarget(null)}>取消</Button>
            <Button variant="error" title="确认删除" onClick={handleDelete}>确认删除</Button>
          </>
        }
      >
        <p className="text-body text-text-primary">
          删除「{PROVIDER_LABELS[deleteTarget?.provider || ''] || deleteTarget?.provider} / {deleteTarget?.bucket}」这套备用配置？
        </p>
      </Modal>
    </div>
  );
}
