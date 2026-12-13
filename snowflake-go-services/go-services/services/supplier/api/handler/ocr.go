package handler

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
)

const (
	volcanoAPIBase  = "https://ark.cn-beijing.volces.com/api/v3"
	volcanoOCRModel = "doubao-seed-1-8-251228"
)

var volcanoAPIKey = os.Getenv("VOLCENGINE_API_KEY")

// OcrProduct 识别出的产品项（对应 Java OcrProductDTO）
type OcrProduct struct {
	ProductName   string  `json:"productName"`
	Specification string  `json:"specification"`
	Length        string  `json:"length"`
	Material      string  `json:"material"`
	Quantity      float64 `json:"quantity"`
	UnitPrice     float64 `json:"unitPrice"`
	Amount        float64 `json:"amount"`
}

// OcrResult 识别结果（对应 Java OcrResultDTO）
type OcrResult struct {
	CompanyName   string       `json:"companyName"`
	Signatory     string       `json:"signatory"`
	TotalAmount   *float64     `json:"totalAmount"`
	LicensePlate  string       `json:"licensePlate"`
	TicketNumber  string       `json:"ticketNumber"`
	Date          string       `json:"date"`
	Phone         string       `json:"phone"`
	TaxIncluded   bool         `json:"taxIncluded"`
	PaymentMethod string       `json:"paymentMethod"`
	DriverPhone   string       `json:"driverPhone"`
	ShippingFee   *float64     `json:"shippingFee"`
	Products      []OcrProduct `json:"products"`
	Success       bool         `json:"success"`
	ErrorMessage  string       `json:"errorMessage"`
}

// OcrTaskResult OCR 任务状态（对应 Java OcrController.OcrTaskResult）
type OcrTaskResult struct {
	TaskID       string
	Status       string // processing / completed / failed
	Message      string
	Result       *OcrResult
	ErrorMessage string
}

// 任务结果缓存（生产环境建议使用 Redis）
var (
	ocrTaskMu    sync.RWMutex
	ocrTaskCache = make(map[string]*OcrTaskResult)
)

// OcrSubmit 提交 OCR 识别任务（异步；对应 Java OcrController.submitTask）
// 请求：{"imageUrl": "..."}
// 响应：{"code":200,"msg":"任务提交成功","data":{"taskId":"xxx"}}
func (h *SupplierHandler) OcrSubmit(c *gin.Context) {
	var params struct {
		ImageURL string `json:"imageUrl"`
	}
	if err := c.ShouldBindJSON(&params); err != nil {
		ajaxError(c, "任务提交失败: 请求参数错误")
		return
	}
	if params.ImageURL == "" {
		ajaxError(c, "图片URL不能为空")
		return
	}

	// 生成任务ID（对应 Java UUID.randomUUID()）
	taskID := fmt.Sprintf("%d-%d", time.Now().UnixNano(), time.Now().UnixMilli()%10000)
	task := &OcrTaskResult{
		TaskID:  taskID,
		Status:  "processing",
		Message: "识别中...",
	}
	ocrTaskMu.Lock()
	ocrTaskCache[taskID] = task
	ocrTaskMu.Unlock()

	// 异步执行 OCR 识别（对应 Java @Async processOcrAsync）
	go h.processOcrAsync(taskID, params.ImageURL)

	ajaxData(c, gin.H{"taskId": taskID})
}

// OcrQuery 查询 OCR 任务结果（对应 Java OcrController.queryTask）
// 响应：{"code":200,"data":{"taskId":"xxx","status":"processing|completed|failed","message":"...","data":{...},"error":"..."}}
func (h *SupplierHandler) OcrQuery(c *gin.Context) {
	taskID := c.Param("taskId")
	ocrTaskMu.RLock()
	task, ok := ocrTaskCache[taskID]
	ocrTaskMu.RUnlock()
	if !ok {
		ajaxError(c, "任务不存在或已过期")
		return
	}
	result := gin.H{
		"taskId":  task.TaskID,
		"status":  task.Status,
		"message": task.Message,
	}
	if task.Status == "completed" {
		result["data"] = task.Result
	} else if task.Status == "failed" {
		result["error"] = task.ErrorMessage
	}
	ajaxData(c, result)
}

// processOcrAsync 异步执行 OCR 识别（对应 Java OcrController.processOcrAsync）
func (h *SupplierHandler) processOcrAsync(taskID, imageURL string) {
	ocrTaskMu.RLock()
	task, ok := ocrTaskCache[taskID]
	ocrTaskMu.RUnlock()
	if !ok || task == nil {
		return
	}
	start := time.Now()
	log.Printf("[Supplier] OCR任务开始: taskId=%s, imageUrl=%s", taskID, imageURL)

	fail := func(errMsg string) {
		ocrTaskMu.Lock()
		task.Status = "failed"
		task.Message = "识别失败"
		task.ErrorMessage = errMsg
		ocrTaskMu.Unlock()
		log.Printf("[Supplier] OCR任务失败: taskId=%s, 耗时=%dms, err=%s",
			taskID, time.Since(start).Milliseconds(), errMsg)
	}

	// 1. 下载图片并转换为 Base64
	base64Image, err := downloadImageAsBase64(imageURL)
	if err != nil {
		fail(err.Error())
		return
	}

	// 2. 调用火山引擎 API
	text, err := callArkOCR(base64Image)
	if err != nil {
		fail(err.Error())
		return
	}

	// 3. 解析返回结果
	result, err := parseOcrResponse(text)
	if err != nil {
		fail(err.Error())
		return
	}
	result.Success = true

	ocrTaskMu.Lock()
	task.Status = "completed"
	task.Message = "识别成功"
	task.Result = result
	ocrTaskMu.Unlock()
	log.Printf("[Supplier] OCR任务完成: taskId=%s, 耗时=%dms", taskID, time.Since(start).Milliseconds())
}

// callArkOCR 调用火山引擎 Ark API（对应 Java OcrServiceImpl.callArkAPI）
func callArkOCR(base64Image string) (string, error) {
	payload := map[string]interface{}{
		"model": volcanoOCRModel,
		"input": []map[string]interface{}{
			{
				"role": "user",
				"content": []map[string]interface{}{
					{"type": "input_image", "image_url": "data:image/jpeg;base64," + base64Image},
					{"type": "input_text", "text": buildOCRPrompt()},
				},
			},
		},
	}
	body, err := json.Marshal(payload)
	if err != nil {
		return "", err
	}

	req, err := http.NewRequest(http.MethodPost, volcanoAPIBase+"/responses", bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+volcanoAPIKey)

	client := &http.Client{Timeout: 60 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	respBody, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("火山引擎API返回错误: HTTP %d, %s", resp.StatusCode, string(respBody))
	}

	// 解析 output 数组 → message → content → output_text
	var apiResp struct {
		Output []map[string]interface{} `json:"output"`
	}
	if err := json.Unmarshal(respBody, &apiResp); err != nil {
		return "", err
	}
	text := extractOcrText(apiResp.Output)
	if text == "" {
		return "", fmt.Errorf("API返回结果为空")
	}
	return text, nil
}

// extractOcrText 从 output 数组中提取文本（对应 Java extractTextFromContentArray）
func extractOcrText(output []map[string]interface{}) string {
	for _, item := range output {
		if item["type"] != "message" {
			continue
		}
		content, ok := item["content"]
		if !ok {
			continue
		}
		// content 可能是字符串
		if s, ok := content.(string); ok && strings.TrimSpace(s) != "" {
			return s
		}
		// content 是数组，查找 output_text
		if arr, ok := content.([]interface{}); ok {
			for _, ci := range arr {
				cm, ok := ci.(map[string]interface{})
				if !ok {
					continue
				}
				if cm["type"] == "output_text" {
					if t, ok := cm["text"].(string); ok {
						return t
					}
				}
			}
		}
	}
	// 兜底：直接查找包含 text 的项
	for _, item := range output {
		if t, ok := item["text"].(string); ok && strings.TrimSpace(t) != "" {
			return t
		}
	}
	return ""
}

// buildOCRPrompt 构建识别提示词（对应 Java OcrServiceImpl.buildPrompt）
func buildOCRPrompt() string {
	return "请识别这张图片中的产品信息，并严格按照以下JSON格式返回结果：\n" +
		"{\n" +
		"  \"companyName\": \"公司名称\",\n" +
		"  \"signatory\": \"签字人姓名\",\n" +
		"  \"totalAmount\": 总金额数字,\n" +
		"  \"licensePlate\": \"车牌号\",\n" +
		"  \"ticketNumber\": \"票号\",\n" +
		"  \"date\": \"时间(YYYY-MM-DD格式)\",\n" +
		"  \"phone\": \"电话(获取任意一个电话即可)\",\n" +
		"  \"taxIncluded\": false,\n" +
		"  \"paymentMethod\": \"付款方式\",\n" +
		"  \"driverPhone\": \"司机电话(没有则为null)\",\n" +
		"  \"shippingFee\": 运费数字(没有则为0),\n" +
		"  \"products\": [\n" +
		"    {\n" +
		"      \"productName\": \"产品名称\",\n" +
		"      \"specification\": \"规格\",\n" +
		"      \"length\": \"长度\",\n" +
		"      \"material\": \"材质\",\n" +
		"      \"quantity\": 数量数字,\n" +
		"      \"unitPrice\": 单价数字,\n" +
		"      \"amount\": 金额数字\n" +
		"    }\n" +
		"  ]\n" +
		"}\n\n" +
		"注意事项：\n" +
		"1. 只返回JSON格式的数据，不要有任何其他文字说明\n" +
		"2. 如果某个字段识别不出来，请用null表示\n" +
		"3. 所有数字字段请去掉货币符号和单位\n" +
		"4. products是一个数组，包含所有产品信息，但不包括运费\n" +
		"5. taxIncluded默认为false(不含税)，除非明确标注含税\n" +
		"6. 电话字段(phone)只需要获取一个电话号码即可，优先获取公司或客户电话\n" +
		"7. 司机电话(driverPhone)如果图片中没有，请填写null\n" +
		"8. 运费(shippingFee)需要单独处理，不要放在products数组中，而是放在外层作为独立字段\n" +
		"9. 如果表格中有“运费”项，请将其金额提取到shippingFee字段，不要作为产品添加到products中\n" +
		"10. 如果没有运费，shippingFee字段请填写0"
}

// parseOcrResponse 解析 API 返回结果为结构化数据（对应 Java parseResponse）
func parseOcrResponse(response string) (*OcrResult, error) {
	jsonStr := extractOcrJSON(response)
	var raw map[string]interface{}
	if err := json.Unmarshal([]byte(jsonStr), &raw); err != nil {
		return nil, fmt.Errorf("解析识别结果失败: %v", err)
	}
	result := &OcrResult{}
	result.CompanyName, _ = raw["companyName"].(string)
	result.Signatory, _ = raw["signatory"].(string)
	if v, ok := raw["totalAmount"].(float64); ok {
		result.TotalAmount = &v
	}
	result.LicensePlate, _ = raw["licensePlate"].(string)
	result.TicketNumber, _ = raw["ticketNumber"].(string)
	result.Date, _ = raw["date"].(string)
	result.Phone, _ = raw["phone"].(string)
	if v, ok := raw["taxIncluded"].(bool); ok {
		result.TaxIncluded = v
	}
	result.PaymentMethod, _ = raw["paymentMethod"].(string)
	result.DriverPhone, _ = raw["driverPhone"].(string)
	if v, ok := raw["shippingFee"].(float64); ok {
		result.ShippingFee = &v
	} else {
		zero := 0.0
		result.ShippingFee = &zero
	}
	if products, ok := raw["products"].([]interface{}); ok {
		result.Products = make([]OcrProduct, 0, len(products))
		for _, p := range products {
			pm, ok := p.(map[string]interface{})
			if !ok {
				continue
			}
			product := OcrProduct{}
			product.ProductName, _ = pm["productName"].(string)
			product.Specification, _ = pm["specification"].(string)
			product.Length, _ = pm["length"].(string)
			product.Material, _ = pm["material"].(string)
			if v, ok := pm["quantity"].(float64); ok {
				product.Quantity = v
			}
			if v, ok := pm["unitPrice"].(float64); ok {
				product.UnitPrice = v
			}
			if v, ok := pm["amount"].(float64); ok {
				product.Amount = v
			}
			result.Products = append(result.Products, product)
		}
	}
	if result.Products == nil {
		result.Products = []OcrProduct{}
	}
	return result, nil
}

// extractOcrJSON 提取 JSON 字符串（去除 markdown 代码块标记；对应 Java extractJSON）
func extractOcrJSON(response string) string {
	jsonStr := strings.TrimSpace(response)
	if strings.HasPrefix(jsonStr, "```json") {
		jsonStr = jsonStr[len("```json"):]
	} else if strings.HasPrefix(jsonStr, "```") {
		jsonStr = jsonStr[3:]
	}
	if strings.HasSuffix(jsonStr, "```") {
		jsonStr = jsonStr[:len(jsonStr)-3]
	}
	return strings.TrimSpace(jsonStr)
}
