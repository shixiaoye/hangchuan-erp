package handler

import (
	"fmt"
	"log"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/notify"
	biz "github.com/snowflake/erp/services/business/model"
)

// 业务端事件通知：把「该谁处理」推到相关人的消息中心（并带上 bizType/bizId，
// 客户端点消息即可直达详情页）。
//
// 全部走 notify.Send —— 异步、超时/失败只记日志：合同已经建好了，不能因为
// 通知服务没起来就把接口返成失败。
const bizAppKey = "business"

// operatorName 当前操作人昵称（网关从 JWT 注入 X-User-Nick），取不到时退化为“系统”
func operatorName(c *gin.Context) string {
	if nick := strings.TrimSpace(c.GetHeader("X-User-Nick")); nick != "" {
		return nick
	}
	if name := strings.TrimSpace(c.GetHeader("X-User-Name")); name != "" {
		return name
	}
	return "系统"
}

// listReviewerIDs 租户内的合同审核人用户 id，用于把「合同提交待审核」发给对的人。
//
// 口径与 isReviewer 保持一致（admin/S/tenant_admin 及 tenant_ 前缀自定义角色），
// 再叠加两道过滤：角色未停用、用户允许登录业务端 —— 否则提醒会发给收不到的人。
func (h *BusinessHandler) listReviewerIDs(tenantID int64) []int64 {
	var ids []int64
	q := h.db.Table("bff_user AS u").
		Joins("JOIN bff_role r ON FIND_IN_SET(r.id, u.role_ids)").
		Where("u.status = '0' AND r.status = '0' AND u.allowed_apps LIKE ?", "%"+bizAppKey+"%").
		Where("r.role_key IN ('admin', 'S', 'tenant_admin') OR LEFT(r.role_key, 7) = 'tenant_'")
	if tenantID > 0 {
		q = q.Where("u.tenant_id = ?", tenantID)
	}
	if err := q.Pluck("DISTINCT u.id", &ids).Error; err != nil {
		log.Printf("[业务通知] 查询审核人失败 tenantId=%d: %v", tenantID, err)
		return nil
	}
	return ids
}

// withoutID 从接收人里剔除某人（提交人自己就是审核人时不该收到待办）
func withoutID(ids []int64, exclude int64) []int64 {
	out := make([]int64, 0, len(ids))
	for _, id := range ids {
		if id != exclude {
			out = append(out, id)
		}
	}
	return out
}

// contractLabel 合同在通知文案里的称呼：优先合同名称，其次编号，最后只能用 id
func contractLabel(ct *biz.BizContract) string {
	if name := strings.TrimSpace(ct.ContractName); name != "" {
		return name
	}
	if no := strings.TrimSpace(ct.ContractNo); no != "" {
		return "编号 " + no
	}
	return fmt.Sprintf("#%d", ct.ID)
}

// notifyContractSubmitted 合同提交后提醒本租户审核人
func (h *BusinessHandler) notifyContractSubmitted(c *gin.Context, ct *biz.BizContract) {
	sender := requestUserID(c)
	receivers := withoutID(h.listReviewerIDs(ct.TenantID), sender)
	if len(receivers) == 0 {
		log.Printf("[业务通知] 合同 %d（租户 %d）没有可用审核人，未发送待办提醒", ct.ID, ct.TenantID)
		return
	}
	// 客户名兜底：APP 建合同只传 customerId 不传 customerName，直接取空值会让审核人
	// 收到的待办缺关键信息（合同详情接口有同样的兜底口径，这里保持一致）
	customer := strings.TrimSpace(ct.CustomerName)
	if customer == "" && ct.CustomerID > 0 {
		var cn string
		h.db.Table("t_company").Where("id = ?", ct.CustomerID).Select("company_name").Take(&cn)
		customer = strings.TrimSpace(cn)
	}
	if customer == "" {
		customer = "未关联客户"
	}
	notify.Send(receivers, notify.Event{
		BizType:  notify.BizTypeContract,
		BizID:    ct.ID,
		Title:    "合同待审核",
		Content:  fmt.Sprintf("%s 提交了合同《%s》（客户：%s，金额 %.2f 元），请及时审核", operatorName(c), contractLabel(ct), customer, ct.Amount),
		SenderID: sender,
		App:      bizAppKey,
	})
}

// notifyContractReviewed 审核结果提醒合同归属业务员
func (h *BusinessHandler) notifyContractReviewed(c *gin.Context, ct *biz.BizContract, approved bool, remark string) {
	if ct.FollowUserID <= 0 {
		log.Printf("[业务通知] 合同 %d 未记录归属业务员，审核结果未推送", ct.ID)
		return
	}
	title := "合同审核通过"
	content := fmt.Sprintf("您提交的合同《%s》已审核通过并生效", contractLabel(ct))
	if !approved {
		title = "合同被驳回"
		if strings.TrimSpace(remark) == "" {
			remark = "未填写原因"
		}
		content = fmt.Sprintf("您提交的合同《%s》未通过审核：%s，请修改后重新提交", contractLabel(ct), remark)
	}
	notify.Send([]int64{ct.FollowUserID}, notify.Event{
		BizType:  notify.BizTypeContract,
		BizID:    ct.ID,
		Title:    title,
		Content:  content,
		SenderID: requestUserID(c), // 审核操作人
		App:      bizAppKey,
	})
}

// notifyFollowTransferred 跟进转移后提醒新负责人
func (h *BusinessHandler) notifyFollowTransferred(c *gin.Context, follow *biz.BizFollowUp, toUserID int64) {
	if toUserID <= 0 {
		return
	}
	label := strings.TrimSpace(follow.Content)
	if label == "" {
		label = fmt.Sprintf("#%d", follow.ID)
	}
	notify.Send([]int64{toUserID}, notify.Event{
		BizType:  notify.BizTypeFollowUp,
		BizID:    follow.ID,
		Title:    "有新的跟进待您处理",
		Content:  fmt.Sprintf("%s 将跟进《%s》转移给您，请及时跟进", operatorName(c), label),
		SenderID: requestUserID(c),
		App:      bizAppKey,
	})
}
