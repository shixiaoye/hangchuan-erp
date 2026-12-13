import React from 'react';
import type { ContractDetailData, ContractPaymentRow } from '@/lib/api';
import { amountToChinese, formatDate } from '@/lib/utils';

interface ContractPrintSheetProps {
  contract: ContractDetailData;
  /** 收款流水（列表批量打印时逐份拉取；详情页直接传入已加载数据） */
  payments?: ContractPaymentRow[];
  /** 批量打印时的序号（从 1 开始），仅用于右上角“第 X / N 张” */
  index?: number;
  total?: number;
}

/** 合同状态（与列表/详情页保持一致） */
const CONTRACT_STATUS_LABEL: Record<number, string> = {
  0: '待审核',
  1: '已生效',
  2: '已驳回',
  3: '失败签约',
};

/** 收款方式（与详情页口径一致） */
const PAY_METHOD_LABEL: Record<string, string> = {
  '1': '对公转账',
  '2': '现金',
  '3': '承兑汇票',
  '4': '其他',
};

/** 金额按千分位，最多保留 2 位小数 */
function formatMoney(value: number | null | undefined): string {
  return `¥${(value ?? 0).toLocaleString('zh-CN', { maximumFractionDigits: 2 })}`;
}

/**
 * 合同信息 A4 单据内容。
 * 外层容器（.print-doc / .print-sheet）由页面提供：屏幕隐藏、打印时按 A4 输出；
 * 一份合同对应一个 .print-sheet，列表批量打印时按张分页。
 */
export function ContractPrintSheet({ contract, payments = [], index, total }: ContractPrintSheetProps) {
  const files = contract.files || [];
  const paymentTotal = payments.reduce((sum, p) => sum + (p.amount || 0), 0);
  const contactText = [contract.contactName, contract.contactMobile].filter(Boolean).join(' / ');

  return (
    <>
      <h1>合 同 信 息 表</h1>
      <div className="print-meta">
        <span>合同编号：{contract.contractNo || '-'}</span>
        <span>打印时间：{formatDate(new Date().toISOString(), 'datetime')}</span>
        {total && total > 1 ? <span>第 {index} / {total} 张</span> : null}
      </div>

      <table className="info">
        <tbody>
          <tr>
            <th>合同名称</th>
            <td colSpan={3}>{contract.contractName || '-'}</td>
          </tr>
          <tr>
            <th>客户名称</th><td>{contract.customerName || contract.companyName || '-'}</td>
            <th>合同状态</th><td>{CONTRACT_STATUS_LABEL[contract.status] || contract.status}</td>
          </tr>
          <tr>
            <th>合同金额</th><td>{formatMoney(contract.amount)}</td>
            <th>已收金额</th><td>{formatMoney(contract.paidAmount)}</td>
          </tr>
          <tr>
            <th>金额大写</th>
            <td colSpan={3}>{amountToChinese(contract.amount) || '-'}</td>
          </tr>
          <tr>
            <th>未收金额</th><td>{formatMoney(contract.unpaidAmount)}</td>
            <th>跟进人</th><td>{contract.followUserName || '-'}</td>
          </tr>
          <tr>
            <th>签订日期</th>
            <td>{contract.contractDate ? formatDate(contract.contractDate, 'date') : '-'}</td>
            <th>创建时间</th>
            <td>{contract.createTime ? formatDate(contract.createTime, 'datetime') : '-'}</td>
          </tr>
          <tr>
            <th>开始日期</th>
            <td>{contract.startDate ? formatDate(contract.startDate, 'date') : '-'}</td>
            <th>结束日期</th>
            <td>{contract.endDate ? formatDate(contract.endDate, 'date') : '-'}</td>
          </tr>
          <tr>
            <th>交付日期</th>
            <td>{contract.deliveryDate ? formatDate(contract.deliveryDate, 'date') : '-'}</td>
            <th>联系人/电话</th><td>{contactText || '-'}</td>
          </tr>
          <tr>
            <th>交付地址</th>
            <td colSpan={3}>{contract.deliveryAddress || '-'}</td>
          </tr>
          <tr>
            <th>备注</th>
            <td colSpan={3}>{contract.remark || '-'}</td>
          </tr>
          {contract.status === 2 && contract.reviewRemark ? (
            <tr>
              <th>驳回原因</th>
              <td colSpan={3}>{contract.reviewRemark}</td>
            </tr>
          ) : null}
        </tbody>
      </table>

      {payments.length > 0 && (
        <>
          <div className="print-section-title">收款记录（{payments.length} 笔）</div>
          <table className="detail">
            <colgroup>
              <col style={{ width: '6%' }} />
              <col style={{ width: '20%' }} />
              <col style={{ width: '18%' }} />
              <col style={{ width: '24%' }} />
              <col style={{ width: '32%' }} />
            </colgroup>
            <thead>
              <tr>
                <th>#</th>
                <th>收款日期</th>
                <th>收款方式</th>
                <th>金额(元)</th>
                <th>备注</th>
              </tr>
            </thead>
            <tbody>
              {payments.map((p, idx) => (
                <tr key={p.id}>
                  <td style={{ textAlign: 'center' }}>{idx + 1}</td>
                  <td>{p.payDate ? formatDate(p.payDate, 'date') : '-'}</td>
                  <td>{PAY_METHOD_LABEL[p.payMethod] || p.payMethod || '未注明'}</td>
                  <td style={{ textAlign: 'right' }}>{formatMoney(p.amount)}</td>
                  <td>{p.remark || '-'}</td>
                </tr>
              ))}
            </tbody>
            <tfoot>
              <tr>
                <td colSpan={3} style={{ textAlign: 'right' }}>合计</td>
                <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>{formatMoney(paymentTotal)}</td>
                <td />
              </tr>
            </tfoot>
          </table>
        </>
      )}

      {files.length > 0 && (
        <>
          <div className="print-section-title">合同附件（{files.length} 份）</div>
          <table className="detail">
            <colgroup>
              <col style={{ width: '6%' }} />
              <col style={{ width: '94%' }} />
            </colgroup>
            <thead>
              <tr>
                <th>#</th>
                <th>附件名称</th>
              </tr>
            </thead>
            <tbody>
              {files.map((f, idx) => (
                <tr key={f.id}>
                  <td style={{ textAlign: 'center' }}>{idx + 1}</td>
                  <td>{f.fileName || '-'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </>
      )}

      <div className="print-sign">
        <div>业务员（签字）：<span className="line" /></div>
        <div>审核人（签字）：<span className="line" /></div>
        <div>客户代表（签字）：<span className="line" /></div>
      </div>
    </>
  );
}