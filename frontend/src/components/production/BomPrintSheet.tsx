import React from 'react';
import type { BomDetailData, BomListData } from '@/lib/api';
import { formatDate } from '@/lib/utils';

interface BomPrintSheetProps {
  /** 已带 details 的 BOM 详情（列表打印前逐张拉取详情） */
  bom: BomListData;
  /** 批量打印时的序号（从 1 开始），仅用于右上角“第 X / N 张” */
  index?: number;
  total?: number;
}

/** BOM 清单状态（与列表页保持一致） */
const BOM_STATUS_LABEL: Record<string, string> = {
  '0': '草稿',
  '1': '待审核',
  '2': '已生效',
  '3': '已驳回',
};

/** 数量按千分位，最多保留 2 位小数（避免浮点尾数上单据） */
function formatNumber(value: number): string {
  return value.toLocaleString('zh-CN', { maximumFractionDigits: 2 });
}

/** 组内单位一致时返回单位，混合单位返回空：kg 与 m 相加后标任一单位都会误导 */
function commonUnit(rows: BomDetailData[]): string {
  const units = Array.from(new Set(rows.map(d => d.unit).filter(Boolean)));
  return units.length === 1 ? units[0] : '';
}

function sumQuantity(rows: BomDetailData[]): number {
  return rows.reduce((sum, d) => sum + (d.requiredQuantity || 0), 0);
}

function sumWeight(rows: BomDetailData[]): number {
  return rows.reduce((sum, d) => sum + (d.totalWeight || 0), 0);
}

/**
 * BOM 清单 A4 单据内容。
 * 外层容器（.print-doc / .print-sheet）由页面提供：屏幕隐藏、打印时按 A4 输出；
 * 一张清单对应一个 .print-sheet，列表批量打印时按张分页。
 */
export function BomPrintSheet({ bom, index, total }: BomPrintSheetProps) {
  const details = bom.details || [];
  // 与详情抽屉同口径：detail_type='2' 为原料，其余（含旧数据空值）归入构件
  const components = details.filter(d => d.detailType !== '2');
  const materials = details.filter(d => d.detailType === '2');

  const compQuantity = sumQuantity(components);
  const compWeight = sumWeight(components);
  const compUnit = commonUnit(components);
  const matQuantity = sumQuantity(materials);
  const matWeight = sumWeight(materials);
  const matUnit = commonUnit(materials);

  return (
    <>
      <h1>BOM 清 单</h1>
      <div className="print-meta">
        <span>BOM编号：{bom.bomNo || '-'}</span>
        <span>生产订单：{bom.productionOrderNo || '-'}</span>
        <span>打印时间：{formatDate(new Date().toISOString(), 'datetime')}</span>
        {total && total > 1 ? <span>第 {index} / {total} 张</span> : null}
      </div>

      <table className="info">
        <tbody>
          <tr>
            <th>生产订单号</th><td>{bom.productionOrderNo || '-'}</td>
            {/* 名称统一取生产订单名称，不使用导入 Excel 的工程名称 */}
            <th>生产订单名称</th><td>{bom.productionOrderName || '-'}</td>
          </tr>
          <tr>
            <th>清单状态</th><td>{BOM_STATUS_LABEL[bom.status] || bom.status || '-'}</td>
            <th>技术员</th><td>{bom.technicianDisplayName || bom.technicianName || '-'}</td>
          </tr>
          <tr>
            <th>构件项数</th><td>{components.length} 项</td>
            <th>原料项数</th><td>{materials.length} 项</td>
          </tr>
          <tr>
            <th>构件总数量</th>
            <td>{formatNumber(compQuantity)}{compUnit ? ` ${compUnit}` : ''}</td>
            <th>构件总重</th>
            <td>{formatNumber(compWeight)} kg</td>
          </tr>
          <tr>
            <th>创建时间</th><td>{bom.createTime ? formatDate(bom.createTime, 'datetime') : '-'}</td>
            <th>导入人</th><td>{bom.reviewerName || bom.createBy || '-'}</td>
          </tr>
          {bom.remark ? (
            <tr>
              <th>备注</th><td colSpan={3}>{bom.remark}</td>
            </tr>
          ) : null}
        </tbody>
      </table>

      <div className="print-section-title">构件清单（{components.length} 项）</div>
      <table className="detail">
        <colgroup>
          {/* 与生产订单单据同口径：编号/名称/规格收窄，单重、总重留足宽度不折行 */}
          <col style={{ width: '5%' }} />
          <col style={{ width: '12%' }} />
          <col style={{ width: '14%' }} />
          <col style={{ width: '17%' }} />
          <col style={{ width: '8%' }} />
          <col style={{ width: '8%' }} />
          <col style={{ width: '9%' }} />
          <col style={{ width: '13%' }} />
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
            <tr><td colSpan={9} style={{ textAlign: 'center', padding: '8mm 0' }}>暂无构件</td></tr>
          )}
        </tbody>
        {components.length > 0 && (
          <tfoot>
            <tr>
              {compUnit ? (
                <>
                  <td colSpan={5} style={{ textAlign: 'right' }}>合计</td>
                  {/* 合计值各占两列（数量跨长度+数量、总重跨单重+总重），大数值也不折行 */}
                  <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                    {formatNumber(compQuantity)} {compUnit}
                  </td>
                  <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                    {formatNumber(compWeight)} kg
                  </td>
                </>
              ) : (
                // 单位不一致时数量相加没有意义，只汇总总重
                <>
                  <td colSpan={6} style={{ textAlign: 'right' }}>合计</td>
                  <td colSpan={3} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                    {formatNumber(compWeight)} kg
                  </td>
                </>
              )}
            </tr>
          </tfoot>
        )}
      </table>

      {materials.length > 0 && (
        <>
          <div className="print-section-title">原料清单（{materials.length} 项）</div>
          <table className="detail">
            <colgroup>
              <col style={{ width: '5%' }} />
              {/* 物料编码为 19 位固定长度，列宽需留足避免折断 */}
              <col style={{ width: '21%' }} />
              <col style={{ width: '13%' }} />
              <col style={{ width: '17%' }} />
              <col style={{ width: '8%' }} />
              <col style={{ width: '11%' }} />
              <col style={{ width: '12%' }} />
              <col style={{ width: '13%' }} />
            </colgroup>
            <thead>
              <tr>
                <th>#</th>
                <th>物料编码</th>
                <th>名称</th>
                <th>规格</th>
                <th>材质</th>
                <th>数量</th>
                <th>总重(kg)</th>
                <th>备注</th>
              </tr>
            </thead>
            <tbody>
              {materials.map((d, idx) => (
                <tr key={d.id}>
                  <td style={{ textAlign: 'center' }}>{idx + 1}</td>
                  <td>{d.materialCode || '-'}</td>
                  <td>{d.productName || '-'}</td>
                  <td>{d.specification || '-'}</td>
                  <td>{d.materialType || '-'}</td>
                  <td style={{ textAlign: 'right' }}>{d.requiredQuantity} {d.unit || ''}</td>
                  <td style={{ textAlign: 'right' }}>{d.totalWeight ? d.totalWeight.toLocaleString() : '-'}</td>
                  <td>{d.remark || '-'}</td>
                </tr>
              ))}
            </tbody>
            <tfoot>
              <tr>
                {matUnit ? (
                  <>
                    <td colSpan={4} style={{ textAlign: 'right' }}>合计</td>
                    <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                      {formatNumber(matQuantity)} {matUnit}
                    </td>
                    <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                      {formatNumber(matWeight)} kg
                    </td>
                  </>
                ) : (
                  // 原料常见米/kg/件混用：单位不一致时只汇总总重，避免把不同单位相加
                  <>
                    <td colSpan={6} style={{ textAlign: 'right' }}>合计</td>
                    <td colSpan={2} style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                      {formatNumber(matWeight)} kg
                    </td>
                  </>
                )}
              </tr>
            </tfoot>
          </table>
        </>
      )}

      <div className="print-sign">
        <div>技术员（签字）：<span className="line" /></div>
        <div>审核人（签字）：<span className="line" /></div>
      </div>
    </>
  );
}