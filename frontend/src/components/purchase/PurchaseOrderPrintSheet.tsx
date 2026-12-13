import React from 'react';
import type { PurchaseOrder } from '@/lib/api';
import { amountToChinese, formatDate } from '@/lib/utils';

interface PurchaseOrderPrintSheetProps {
  order: PurchaseOrder;
  /** 批量打印时的序号（从 1 开始），仅用于右上角“第 X / N 张” */
  index?: number;
  total?: number;
}

/** 采购订单状态（与列表/详情页保持一致） */
const ORDER_STATUS_LABEL: Record<string, string> = {
  '0': '待审核',
  '1': '已审核',
  '2': '已驳回',
  '3': '执行中',
  '4': '部分到货',
  '5': '全部到货',
  '6': '已完成',
  '9': '已取消',
};

/** 金额按千分位，最多保留 2 位小数 */
function formatMoney(value: number | null | undefined): string {
  return `¥${(value ?? 0).toLocaleString('zh-CN', { maximumFractionDigits: 2 })}`;
}

/** 数量最多保留 2 位小数，避免 1.2300000001 这类浮点尾数 */
function formatQuantity(value: number | null | undefined): string {
  return (value ?? 0).toLocaleString('zh-CN', { maximumFractionDigits: 2 });
}

/**
 * 采购订单 A4 单据内容。
 * 外层容器（.print-doc / .print-sheet）由页面提供：屏幕隐藏、打印时按 A4 输出；
 * 一张订单对应一个 .print-sheet，列表批量打印时按张分页。
 */
export function PurchaseOrderPrintSheet({ order, index, total }: PurchaseOrderPrintSheetProps) {
  const items = order.detailList || [];
  // 明细金额优先取逐行金额，缺失时按数量×单价兜底
  const detailAmount = items.reduce((sum, it) => sum + (it.amount || it.orderQuantity * it.unitPrice || 0), 0);
  const totalAmount = detailAmount || order.totalAmount || 0;
  const totalQuantity = items.reduce((sum, it) => sum + (it.orderQuantity || 0), 0);
  const units = Array.from(new Set(items.map(it => it.unit).filter(Boolean)));
  const quantityUnit = units.length === 1 ? units[0] : '';
  const contactText = [order.contactPerson, order.contactPhone].filter(Boolean).join(' / ');

  return (
    <>
      <h1>采 购 订 单</h1>
      <div className="print-meta">
        <span>订单编号：{order.orderNo || '-'}</span>
        <span>打印时间：{formatDate(new Date().toISOString(), 'datetime')}</span>
        {total && total > 1 ? <span>第 {index} / {total} 张</span> : null}
      </div>

      <table className="info">
        <tbody>
          <tr>
            <th>供应商</th><td>{order.supplierName || '-'}</td>
            <th>订单状态</th><td>{ORDER_STATUS_LABEL[order.status] || order.status || '-'}</td>
          </tr>
          <tr>
            <th>联系人/电话</th><td>{contactText || '-'}</td>
            <th>审核人</th><td>{order.reviewerName || '-'}</td>
          </tr>
          <tr>
            <th>下单日期</th>
            <td>{order.orderDate ? formatDate(order.orderDate, 'date') : '-'}</td>
            <th>预计交期</th>
            <td>{order.expectedDeliveryDate ? formatDate(order.expectedDeliveryDate, 'date') : '-'}</td>
          </tr>
          <tr>
            <th>订单金额</th><td>{formatMoney(totalAmount)}</td>
            <th>明细行数</th><td>{items.length} 行</td>
          </tr>
          <tr>
            <th>金额大写</th>
            <td colSpan={3}>{amountToChinese(totalAmount) || '-'}</td>
          </tr>
          <tr>
            <th>结算方式</th><td>{order.paymentTerms || order.paymentMethod || '-'}</td>
            <th>创建时间</th>
            <td>{order.createTime ? formatDate(order.createTime, 'datetime') : '-'}</td>
          </tr>
          <tr>
            <th>收货地址</th>
            <td colSpan={3}>{order.deliveryAddress || '-'}</td>
          </tr>
          <tr>
            <th>备注</th>
            <td colSpan={3}>{order.remark || '-'}</td>
          </tr>
          {order.status === '2' && order.reviewRemark ? (
            <tr>
              <th>驳回原因</th>
              <td colSpan={3}>{order.reviewRemark}</td>
            </tr>
          ) : null}
          {order.status === '9' && order.cancelReason ? (
            <tr>
              <th>取消原因</th>
              <td colSpan={3}>{order.cancelReason}</td>
            </tr>
          ) : null}
        </tbody>
      </table>

      <div className="print-section-title">采购明细（{items.length} 行）</div>
      <table className="detail">
        <colgroup>
          <col style={{ width: '4%' }} />
          <col style={{ width: '24%' }} />
          <col style={{ width: '18%' }} />
          <col style={{ width: '10%' }} />
          <col style={{ width: '10%' }} />
          <col style={{ width: '7%' }} />
          <col style={{ width: '13%' }} />
          <col style={{ width: '14%' }} />
        </colgroup>
        <thead>
          <tr>
            <th>#</th>
            <th>物料名称</th>
            <th>规格</th>
            <th>订购数量</th>
            <th>已收数量</th>
            <th>单位</th>
            <th>单价(元)</th>
            <th>金额(元)</th>
          </tr>
        </thead>
        <tbody>
          {items.length === 0 ? (
            <tr>
              <td colSpan={8} style={{ textAlign: 'center' }}>暂无明细</td>
            </tr>
          ) : items.map((it, idx) => (
            <tr key={it.id}>
              <td style={{ textAlign: 'center' }}>{idx + 1}</td>
              <td>{it.materialName || '-'}</td>
              <td>{it.specification || '-'}</td>
              <td style={{ textAlign: 'right' }}>{formatQuantity(it.orderQuantity)}</td>
              <td style={{ textAlign: 'right' }}>{formatQuantity(it.receivedQuantity)}</td>
              <td style={{ textAlign: 'center' }}>{it.unit || '-'}</td>
              <td style={{ textAlign: 'right' }}>{formatMoney(it.unitPrice)}</td>
              <td style={{ textAlign: 'right' }}>{formatMoney(it.amount)}</td>
            </tr>
          ))}
        </tbody>
        <tfoot>
          <tr>
            <td colSpan={3} style={{ textAlign: 'right' }}>合计</td>
            <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>{formatQuantity(totalQuantity)}{quantityUnit ? ` ${quantityUnit}` : ''}</td>
            <td />
            <td />
            <td />
            <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>{formatMoney(totalAmount)}</td>
          </tr>
        </tfoot>
      </table>

      <div className="print-sign">
        <div>采购员（签字）：<span className="line" /></div>
        <div>审核人（签字）：<span className="line" /></div>
        <div>供应商确认（签字）：<span className="line" /></div>
      </div>
    </>
  );
}