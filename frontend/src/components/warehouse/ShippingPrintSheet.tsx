import React from 'react';
import type { ShippingRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';

interface ShippingPrintSheetProps {
  row: ShippingRow;
  /** 批量打印时的序号（从 1 开始），仅用于右上角“第 X / N 张” */
  index?: number;
  total?: number;
}

/**
 * 发货单 A4 单据内容。
 * 外层容器（.print-doc / .print-sheet）由页面提供：屏幕隐藏、打印时按 A4 输出；
 * 一张发货单对应一个 .print-sheet，批量打印时按张分页。
 */
export function ShippingPrintSheet({ row, index, total }: ShippingPrintSheetProps) {
  const totalTon = row.totalWeightTon ?? 0;

  return (
    <>
      <h1>发 货 单</h1>
      <div className="print-meta">
        <span>单号：{row.shippingNo}</span>
        <span>发货日期：{row.deliveryDate ? formatDate(row.deliveryDate, 'date') : formatDate(row.createTime, 'date')}</span>
        {total && total > 1 ? <span>第 {index} / {total} 张</span> : null}
      </div>

      <table className="info">
        <tbody>
          <tr>
            <th>生产订单</th><td>{row.productionOrderNo || '-'}</td>
            <th>项目</th><td>{row.projectName || '-'}</td>
          </tr>
          <tr>
            <th>产品</th><td>{row.productName || '-'}</td>
            <th>收货客户</th><td>{row.customerName || '-'}</td>
          </tr>
          <tr>
            <th>合同号</th><td>{row.contractNo || '-'}</td>
            <th>发货仓库</th><td>{row.warehouseName || '-'}</td>
          </tr>
          <tr>
            <th>车牌号</th><td>{row.licensePlate || '-'}</td>
            <th>司机</th><td>{row.driverName ? `${row.driverName}${row.driverPhone ? ` / ${row.driverPhone}` : ''}` : '-'}</td>
          </tr>
          <tr>
            <th>发货人</th><td>{row.outboundPersonName || '-'}</td>
            <th>发货时间</th><td>{row.outboundTime ? formatDate(row.outboundTime, 'datetime') : '-'}</td>
          </tr>
          <tr>
            <th>收货地址</th><td colSpan={3}>{row.deliveryAddress || '-'}</td>
          </tr>
        </tbody>
      </table>

      <div className="print-section-title">发货构件明细</div>
      <table className="detail">
        <colgroup>
          <col style={{ width: '6%' }} />
          <col style={{ width: '18%' }} />
          <col style={{ width: '31%' }} />
          <col style={{ width: '11%' }} />
          <col style={{ width: '10%' }} />
          <col style={{ width: '13%' }} />
          <col style={{ width: '11%' }} />
        </colgroup>
        <thead>
          <tr>
            <th>#</th>
            <th>构件编号</th>
            <th>名称/规格</th>
            <th>单重(kg)</th>
            <th>数量</th>
            <th>预估重量(吨)</th>
            <th>备注</th>
          </tr>
        </thead>
        <tbody>
          {(row.detailList || []).map((d, idx) => (
            <tr key={d.id}>
              <td style={{ textAlign: 'center' }}>{idx + 1}</td>
              <td>{d.componentCode || '-'}</td>
              <td>{d.materialName || ''}{d.spec ? ` · ${d.spec}` : ''}</td>
              <td style={{ textAlign: 'right' }}>{d.unitWeight ?? '-'}</td>
              <td style={{ textAlign: 'right' }}>{d.shipQty} {d.unit || ''}</td>
              <td style={{ textAlign: 'right' }}>{(d.weightTon ?? 0).toFixed(2)}</td>
              <td>{d.remark || '-'}</td>
            </tr>
          ))}
          {!row.detailList?.length && (
            <tr><td colSpan={7} style={{ textAlign: 'center', padding: '8mm 0' }}>暂无明细</td></tr>
          )}
        </tbody>
        {row.detailList && row.detailList.length > 0 && (
          <tfoot>
            <tr>
              <td colSpan={4} style={{ textAlign: 'center' }}>合计</td>
              <td style={{ textAlign: 'right' }}>{row.totalQuantity ?? '-'} 件</td>
              <td style={{ textAlign: 'right' }}>{totalTon.toFixed(2)} 吨</td>
              <td />
            </tr>
          </tfoot>
        )}
      </table>

      {row.remark ? <div className="print-remark">备注：{row.remark}</div> : null}

      <div className="print-sign">
        <div>发货人（签字）：<span className="line" /></div>
        <div>收货人（签字）：<span className="line" /></div>
      </div>
    </>
  );
}