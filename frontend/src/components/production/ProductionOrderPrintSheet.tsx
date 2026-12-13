import React from 'react';
import type { BomDetailData, ProductionOrder } from '@/lib/api';
import { amountToChinese, formatDate } from '@/lib/utils';

interface ProductionOrderPrintSheetProps {
  order: ProductionOrder;
  components: BomDetailData[];
  /** 批量打印时的序号（从 1 开始），仅用于右上角“第 X / N 张” */
  index?: number;
  total?: number;
}

/** 生产订单状态（与列表/详情页保持一致） */
const ORDER_STATUS_LABEL: Record<string, string> = {
  '0': '待传BOM清单',
  '1': '设计中',
  '2': '待审核',
  '3': '已审核',
  '4': '生产中',
  '5': '已完成',
  '9': '已取消',
};

/**
 * 生产订单 A4 单据内容。
 * 外层容器（.print-doc / .print-sheet）由页面提供：屏幕隐藏、打印时按 A4 输出；
 * 一张订单对应一个 .print-sheet，列表批量打印时按张分页。
 */
export function ProductionOrderPrintSheet({ order, components, index, total }: ProductionOrderPrintSheetProps) {
  const totalWeight = components.reduce((sum, d) => sum + (d.totalWeight || 0), 0);
  const totalWeightTon = totalWeight / 1000;
  const totalQuantity = components.reduce((sum, d) => sum + (d.requiredQuantity || 0), 0);
  // 合计行展示：数量按最多 2 位小数，总重按千分位
  const totalQuantityText = totalQuantity.toLocaleString('zh-CN', { maximumFractionDigits: 2 });
  const totalWeightText = totalWeight.toLocaleString('zh-CN', { maximumFractionDigits: 2 });
  // 构件单位一致时在数量后标注单位（件/根/套…），混合单位则不标
  const units = Array.from(new Set(components.map(d => d.unit).filter(Boolean)));
  const quantityUnit = units.length === 1 ? units[0] : '';
  const contractAmount = order.contractAmount || 0;

  return (
    <>
      <h1>生 产 订 单</h1>
      <div className="print-meta">
        <span>订单号：{order.orderNo}</span>
        <span>状态：{ORDER_STATUS_LABEL[order.status] || order.status}</span>
        <span>打印时间：{formatDate(new Date().toISOString(), 'datetime')}</span>
        {total && total > 1 ? <span>第 {index} / {total} 张</span> : null}
      </div>

      <table className="info">
        <tbody>
          <tr>
            <th>客户名称</th><td>{order.customerName || '-'}</td>
            <th>产品名称</th><td>{order.productName || '-'}</td>
          </tr>
          <tr>
            <th>产品规格</th><td>{order.productSpec || '-'}</td>
            <th>生产数量</th><td>{order.productQuantity} {order.unit || ''}</td>
          </tr>
          <tr>
            <th>合同号</th><td>{order.contractNo || '-'}</td>
            <th>合同金额</th>
            <td>{contractAmount ? `¥${contractAmount.toLocaleString()}` : '-'}</td>
          </tr>
          <tr>
            <th>金额大写</th>
            <td colSpan={3}>{contractAmount ? amountToChinese(contractAmount) : '-'}</td>
          </tr>
          <tr>
            <th>技术员</th><td>{order.technicianDisplayName || order.technicianName || '-'}</td>
            <th>生产负责人</th><td>{order.productionManagerDisplayName || order.productionManagerName || '-'}</td>
          </tr>
          <tr>
            <th>计划开始</th><td>{order.planStartDate ? formatDate(order.planStartDate, 'date') : '-'}</td>
            <th>计划完成</th><td>{order.planEndDate ? formatDate(order.planEndDate, 'date') : '-'}</td>
          </tr>
          <tr>
            <th>交付日期</th><td>{order.deliveryDate ? formatDate(order.deliveryDate, 'date') : '-'}</td>
            <th>创建时间</th><td>{order.createTime ? formatDate(order.createTime, 'datetime') : '-'}</td>
          </tr>
          <tr>
            <th>创建人</th><td>{order.createByName || order.createBy || '-'}</td>
            <th>审核人</th><td>{order.reviewerDisplayName || order.reviewerName || '-'}</td>
          </tr>
          <tr>
            <th>备注</th><td colSpan={3}>{order.remark || '-'}</td>
          </tr>
        </tbody>
      </table>

      <div className="print-section-title">
        构件清单（{components.length} 项，总重 {totalWeightTon.toFixed(2)} 吨）
      </div>
      <table className="detail">
        <colgroup>
          {/* 编号/名称/规格适度收窄，保证单重、总重有足够宽度不折行 */}
          <col style={{ width: '5%' }} />
          <col style={{ width: '12%' }} />
          <col style={{ width: '14%' }} />
          <col style={{ width: '17%' }} />
          <col style={{ width: '8%' }} />
          <col style={{ width: '7%' }} />
          <col style={{ width: '9%' }} />
          <col style={{ width: '14%' }} />
          <col style={{ width: '14%' }} />
        </colgroup>
        <thead>
          <tr>
            <th>#</th>
            <th>构件编号</th>
            <th>构件名称</th>
            <th>规格</th>
            <th>材质</th>
            <th>长度</th>
            <th>数量</th>
            <th>单重(kg)</th>
            <th>总重(kg)</th>
          </tr>
        </thead>
        <tbody>
          {components.map((d, idx) => (
            <tr key={d.id}>
              <td style={{ textAlign: 'center' }}>{idx + 1}</td>
              <td>{d.materialCode || '-'}</td>
              <td>{d.productName || '-'}</td>
              <td>{d.specification || '-'}</td>
              <td>{d.materialType || '-'}</td>
              <td>{d.length || '-'}</td>
              <td style={{ textAlign: 'right' }}>{d.requiredQuantity} {d.unit || ''}</td>
              <td style={{ textAlign: 'right' }}>{d.unitWeight || '-'}</td>
              <td style={{ textAlign: 'right' }}>{d.totalWeight ? d.totalWeight.toLocaleString() : '-'}</td>
            </tr>
          ))}
          {components.length === 0 && (
            <tr><td colSpan={9} style={{ textAlign: 'center', padding: '8mm 0' }}>暂无构件清单</td></tr>
          )}
        </tbody>
        {components.length > 0 && (
          <tfoot>
            <tr>
              <td colSpan={5} style={{ textAlign: 'right' }}>合计</td>
              {/* 合计值各占两列（数量跨长度+数量、总重跨单重+总重），大数值也不折行 */}
              <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                {totalQuantityText}{quantityUnit ? ` ${quantityUnit}` : ''}
              </td>
              <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                {totalWeightText} kg
              </td>
            </tr>
          </tfoot>
        )}
      </table>

      <div className="print-sign">
        <div>技术员（签字）：<span className="line" /></div>
        <div>生产负责人（签字）：<span className="line" /></div>
      </div>
    </>
  );
}