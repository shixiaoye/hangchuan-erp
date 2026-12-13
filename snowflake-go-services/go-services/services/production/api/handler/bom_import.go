package handler

import (
	"fmt"
	"io"
	"mime/multipart"
	"regexp"
	"strconv"
	"strings"
	"sync/atomic"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	pm "github.com/snowflake/erp/services/production/model"
	"github.com/xuri/excelize/v2"
	"gorm.io/gorm"
)

// BomImportHandler BOM Excel 双文件导入（构件清单 + 提料单）
// 流程：preview 解析预检（不落库）→ confirm 确认导入（事务落库）
type BomImportHandler struct {
	db *gorm.DB
}

func NewBomImportHandler(db *gorm.DB) *BomImportHandler {
	return &BomImportHandler{db: db}
}

func (h *BomImportHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.POST("/boms/import/preview", h.Preview)
	rg.POST("/boms/import/confirm", h.Confirm)
}

// ---------- 数据模型 ----------

// ImportRow 解析后的单行数据（构件/原料通用）
type ImportRow struct {
	Code        string   `json:"code"`        // 构件编号（构件清单）或物料编码（原料）
	Name        string   `json:"name"`        // 名称
	Spec        string   `json:"spec"`        // 规格
	Material    string   `json:"material"`    // 材质
	Length      string   `json:"length"`      // 长度
	Unit        string   `json:"unit"`        // 单位
	Qty         float64  `json:"qty"`         // 数量
	UnitWeight  float64  `json:"unitWeight"`  // 单重
	TotalWeight float64  `json:"totalWeight"` // 总重
	Remark      string   `json:"remark"`      // 备注
	LineNo      int      `json:"lineNo"`      // 源文件行号（1-based，用于错误定位）
	Errors      []string `json:"errors"`      // 该行解析错误
}

// AutoCreateItem 待自动建码的物料
type AutoCreateItem struct {
	Name        string  `json:"name"`
	Spec        string  `json:"spec"`
	Material    string  `json:"material"`
	Unit        string  `json:"unit"`
	Category    string  `json:"category"`
	Qty         float64 `json:"qty"`
	TotalWeight float64 `json:"totalWeight"`
}

// PreviewResult 预检结果
type PreviewResult struct {
	OrderID          int64             `json:"orderId"`
	OrderNo          string            `json:"orderNo"`
	ProjectName      string            `json:"projectName"`
	ComponentCount   int               `json:"componentCount"`
	MaterialCount    int               `json:"materialCount"`
	ComponentWeight  float64           `json:"componentWeight"`
	MaterialWeight   float64           `json:"materialWeight"`
	WeightDiff       float64           `json:"weightDiff"`        // 构件总重 - 提料单总重
	WeightDiffPct    float64           `json:"weightDiffPercent"` // 偏差百分比（相对构件总重）
	Matched          []*ImportRow      `json:"matched"`           // 已匹配到物料的原料行
	AutoCreate       []*AutoCreateItem `json:"autoCreate"`        // 需自动建码的原料行
	ErrorRows        []*ImportRow      `json:"errorRows"`         // 解析失败行
	ComponentPreview []*ImportRow      `json:"componentPreview"`  // 构件前 20 条预览
}

// ---------- 表头列别名（兼容不同拆图软件模板） ----------

var componentHeaderAliases = map[string][]string{
	"code":        {"构件编号", "编号", "构件号", "构件id", "构件编码", "零件编号"},
	"spec":        {"构件主型材", "主型材", "型材规格", "型材", "规格", "截面", "截面规格"},
	"length":      {"长度(mm)", "长度（mm）", "长度", "定尺长度"},
	"material":    {"材质", "材料", "钢号", "材料牌号"},
	"qty":         {"数量", "件数", "个数", "构件数量"},
	"unitWeight":  {"单重", "单件重", "单件重量", "单重(kg)"},
	"totalWeight": {"总重", "总重量", "合计重", "总重(kg)"},
	"remark":      {"备注", "说明"},
}

var materialHeaderAliases = map[string][]string{
	"name":        {"材料名称", "物料名称", "名称", "品名"},
	"material":    {"材质", "材料", "钢号", "材料牌号"},
	"thickness":   {"厚度(mm)", "厚度（mm）", "厚度", "规格", "型材规格", "型号"},
	"width":       {"宽度(mm)", "宽度（mm）", "宽度"},
	"length":      {"长度(mm)", "长度（mm）", "长度"},
	"qty":         {"数量", "用量", "需求数量", "合计数量"},
	"unit":        {"单位"},
	"totalWeight": {"重量", "总重", "总重量", "重量(kg)", "重 量(kg)"},
	"remark":      {"备注", "用途", "使用部位"},
}

// ---------- 工具函数 ----------

// normalizeHeader 表头归一化：全角→半角、去空格、小写
func normalizeHeader(s string) string {
	replacer := strings.NewReplacer("（", "(", "）", ")", "　", "", " ", "", "\t", "", "\n", "")
	s = replacer.Replace(s)
	s = strings.ToLower(s)
	return s
}

// normalizeSpec 规格归一化：全角→半角、去空格、统一大写
func normalizeSpec(s string) string {
	var b strings.Builder
	for _, r := range s {
		switch {
		case r >= 0xFF01 && r <= 0xFF5E:
			b.WriteRune(r - 0xFEE0) // 全角转半角
		case r == ' ' || r == '\t' || r == '\u3000':
			continue
		default:
			b.WriteRune(r)
		}
	}
	return strings.ToUpper(b.String())
}

// cleanNum 数量字符串 → float（去千分位逗号、去单位）
func cleanNum(s string) float64 {
	s = strings.TrimSpace(s)
	s = strings.ReplaceAll(s, ",", "")
	s = strings.ReplaceAll(s, "，", "")
	if f, err := strconv.ParseFloat(s, 64); err == nil {
		return f
	}
	return 0
}

// isSectionSpec 判断是否为型材规格（含字母前缀或 * 或 [] 等），而非纯数值板材厚度
func isSectionSpec(s string) bool {
	if s == "" {
		return false
	}
	ns := normalizeSpec(s)
	if strings.ContainsAny(ns, "*[]()") {
		return true
	}
	// 字母/[]/O 开头（如 D12、L63*5、O32*2.5、[]150*10、T150）
	if matched, _ := regexp.MatchString(`^[A-Z\[\]O]+\d`, ns); matched {
		return true
	}
	// 纯数字视为板材厚度
	if _, err := strconv.ParseFloat(ns, 64); err == nil {
		return false
	}
	return false
}

// findHeaderRow 在前 maxScan 行内定位表头行，返回列索引映射（归一化表头 → 列索引）
func findHeaderRow(rows [][]string, aliases map[string][]string, keys []string, maxScan int) (map[string]int, string, int) {
	// 别名 → 归一化关键字
	aliasNorm := make(map[string][]string)
	for field, list := range aliases {
		for _, a := range list {
			aliasNorm[normalizeHeader(a)] = append(aliasNorm[normalizeHeader(a)], field)
		}
	}
	for i := 0; i < len(rows) && i < maxScan; i++ {
		row := rows[i]
		colMap := make(map[string]int)
		hit := 0
		for j, cell := range row {
			nh := normalizeHeader(cell)
			if nh == "" {
				continue
			}
			if fields, ok := aliasNorm[nh]; ok {
				if _, exists := colMap[fields[0]]; !exists {
					colMap[fields[0]] = j
					hit++
				}
			}
		}
		// 必须命中至少 2 个关键列才算表头
		keyHits := 0
		for _, k := range keys {
			if _, ok := colMap[k]; ok {
				keyHits++
			}
		}
		if hit >= 3 && keyHits >= 1 {
			return colMap, "ok", i
		}
	}
	return nil, "", -1
}

// ---------- 文件解析 ----------

// parseComponentFile 解析构件清单（构件编号|主型材|长度|材质|数量|单重|总重）
func parseComponentFile(file io.Reader, filename string) ([]*ImportRow, string, string, error) {
	f, err := excelize.OpenReader(file)
	if err != nil {
		return nil, "", "", fmt.Errorf("读取文件 %s 失败: %v", filename, err)
	}
	defer f.Close()
	sheet := f.GetSheetName(0)
	rows, err := f.GetRows(sheet)
	if err != nil {
		return nil, "", "", fmt.Errorf("解析工作表失败: %v", err)
	}
	colMap, _, headerIdx := findHeaderRow(rows, componentHeaderAliases, []string{"code", "spec"}, 15)
	if headerIdx < 0 {
		return nil, "", "", fmt.Errorf("未找到构件清单表头（需包含: 构件编号/主型材 列）")
	}
	get := func(i int, key string) string {
		j, ok := colMap[key]
		if !ok || j >= len(rows[i]) {
			return ""
		}
		return strings.TrimSpace(rows[i][j])
	}
	var out []*ImportRow
	for i := headerIdx + 1; i < len(rows); i++ {
		code := get(i, "code")
		spec := get(i, "spec")
		if code == "" && spec == "" {
			continue // 空行
		}
		if strings.Contains(code, "合计") || strings.Contains(code, "总计") {
			continue
		}
		row := &ImportRow{
			Code:        code,
			Spec:        spec,
			Material:    get(i, "material"),
			Length:      get(i, "length"),
			Unit:        "件",
			Qty:         cleanNum(get(i, "qty")),
			UnitWeight:  cleanNum(get(i, "unitWeight")),
			TotalWeight: cleanNum(get(i, "totalWeight")),
			Remark:      get(i, "remark"),
			LineNo:      i + 1,
		}
		if row.Qty == 0 {
			row.Errors = append(row.Errors, "数量为空或非法")
		}
		if row.Spec == "" {
			row.Errors = append(row.Errors, "主型材规格为空")
		}
		out = append(out, row)
	}
	return out, "", "", nil
}

// parseMaterialFile 解析提料单（材料名称|材质|厚度|宽度|长度|数量|单位|重量|备注）
// 型材的规格写在"厚度"列（如 CC220-2.5-20-75）；板材用 厚度*宽度*长度 拼规格
func parseMaterialFile(file io.Reader, filename string) ([]*ImportRow, string, error) {
	f, err := excelize.OpenReader(file)
	if err != nil {
		return nil, "", fmt.Errorf("读取文件 %s 失败: %v", filename, err)
	}
	defer f.Close()
	sheet := f.GetSheetName(0)
	rows, err := f.GetRows(sheet)
	if err != nil {
		return nil, "", fmt.Errorf("解析工作表失败: %v", err)
	}
	colMap, _, headerIdx := findHeaderRow(rows, materialHeaderAliases, []string{"name", "qty"}, 15)
	if headerIdx < 0 {
		return nil, "", fmt.Errorf("未找到提料单表头（需包含: 材料名称/数量 列）")
	}
	// 工程名称：表头前的"工程名称"行
	projectName := ""
	for i := 0; i < headerIdx; i++ {
		for _, cell := range rows[i] {
			if strings.Contains(cell, "工程名称") {
				for _, c := range rows[i] {
					if strings.TrimSpace(c) != "" && !strings.Contains(c, "工程名称") {
						projectName = strings.TrimSpace(c)
						break
					}
				}
				break
			}
		}
		if projectName != "" {
			break
		}
	}
	get := func(i int, key string) string {
		j, ok := colMap[key]
		if !ok || j >= len(rows[i]) {
			return ""
		}
		return strings.TrimSpace(rows[i][j])
	}
	var out []*ImportRow
	for i := headerIdx + 1; i < len(rows); i++ {
		name := get(i, "name")
		specRaw := get(i, "thickness")
		qtyRaw := get(i, "qty")
		if name == "" && specRaw == "" && qtyRaw == "" {
			continue // 空行
		}
		if strings.Contains(name, "合计") || strings.Contains(name, "总计") {
			continue
		}
		// 规格判定：型材规格直接用；纯数字且宽度有值 → 板材 厚度*宽度*长度
		spec := specRaw
		if !isSectionSpec(specRaw) {
			w := get(i, "width")
			l := get(i, "length")
			if l == specRaw {
				l = "" // excelize 合并单元格会把厚度列值填充到长度列，去重
			}
			if w != "" || l != "" {
				parts := []string{}
				if specRaw != "" {
					parts = append(parts, specRaw)
				}
				if w != "" {
					parts = append(parts, w)
				}
				if l != "" {
					parts = append(parts, l)
				}
				spec = strings.Join(parts, "*")
			}
		}
		unit := get(i, "unit")
		if unit == "" {
			unit = "件"
		}
		qty := cleanNum(qtyRaw)
		totalW := cleanNum(get(i, "totalWeight"))
		// 表尾说明/噪声行：规格、数量、重量全空则跳过（如合并表尾文字）
		if spec == "" && qty == 0 && totalW == 0 {
			continue
		}
		// 按重量计量的零件块（KG）：数量列常为空，数量=总重
		isWeightUnit := unit == "KG" || unit == "kg" || unit == "千克" || unit == "公斤"
		if isWeightUnit && qty == 0 && totalW > 0 {
			qty = totalW
		}
		// 长度列去重：合并单元格填充时厚度值会出现在长度列
		lengthVal := get(i, "length")
		if lengthVal == specRaw {
			lengthVal = ""
		}
		row := &ImportRow{
			Name:        name,
			Spec:        spec,
			Material:    get(i, "material"),
			Length:      lengthVal,
			Unit:        unit,
			Qty:         qty,
			TotalWeight: totalW,
			Remark:      get(i, "remark"),
			LineNo:      i + 1,
		}
		if row.Spec == "" {
			row.Errors = append(row.Errors, "规格为空")
		} else if row.Qty == 0 {
			row.Errors = append(row.Errors, "数量为空或非法")
		}
		out = append(out, row)
	}
	return out, projectName, nil
}

// ---------- 物料匹配 ----------

// materialMatchResult 物料匹配结果
type materialMatchResult struct {
	MaterialID   int64  `json:"materialId"`
	MaterialCode string `json:"materialCode"`
	MaterialName string `json:"materialName"`
	Matched      bool   `json:"matched"`
}

// matchMaterial 按（规格归一化+材质）匹配 t_material；材质为空时仅按规格
func (h *BomImportHandler) matchMaterial(spec, materialType, name string) materialMatchResult {
	ns := normalizeSpec(spec)
	if ns == "" {
		return materialMatchResult{}
	}
	var rows []struct {
		ID            int64
		MaterialCode  string
		MaterialName  string
		Specification string
		MaterialType  string
	}
	// 1. 规格归一化 + 材质
	q := h.db.Table("t_material").Where("specification IS NOT NULL AND specification != ''")
	q = q.Where("REPLACE(REPLACE(REPLACE(UPPER(specification),' ',''),'（','('),'）',')') = ?", ns)
	if materialType != "" {
		q = q.Where("material_type = ?", materialType)
	}
	q.Limit(5).Scan(&rows)
	if len(rows) > 0 {
		return materialMatchResult{rows[0].ID, rows[0].MaterialCode, rows[0].MaterialName, true}
	}
	// 2. material_code 精确等于规格
	h.db.Table("t_material").Where("material_code = ?", spec).Limit(1).Scan(&rows)
	if len(rows) > 0 {
		return materialMatchResult{rows[0].ID, rows[0].MaterialCode, rows[0].MaterialName, true}
	}
	// 3. 仅规格归一化（不限定材质）
	h.db.Table("t_material").Where("specification IS NOT NULL AND specification != ''").
		Where("REPLACE(REPLACE(REPLACE(UPPER(specification),' ',''),'（','('),'）',')') = ?", ns).
		Limit(1).Scan(&rows)
	if len(rows) > 0 {
		return materialMatchResult{rows[0].ID, rows[0].MaterialCode, rows[0].MaterialName, true}
	}
	return materialMatchResult{}
}

// ---------- 预检 ----------

func (h *BomImportHandler) Preview(c *gin.Context) {
	orderID, _ := strconv.ParseInt(c.PostForm("orderId"), 10, 64)
	if orderID <= 0 {
		response.BadRequest(c, "orderId 参数不能为空")
		return
	}
	compFile, err := c.FormFile("componentFile")
	if err != nil {
		response.BadRequest(c, "缺少构件清单文件 componentFile")
		return
	}
	matFile, err := c.FormFile("materialFile")
	if err != nil {
		response.BadRequest(c, "缺少提料单文件 materialFile")
		return
	}
	var order pm.ProductionOrder
	if err := h.db.First(&order, orderID).Error; err != nil {
		response.Error(c, 500, "生产订单不存在")
		return
	}
	// 解析两个文件
	compRows, _, _, err := parseComponentFile(mustOpen(compFile), compFile.Filename)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	matRows, projectName, err := parseMaterialFile(mustOpen(matFile), matFile.Filename)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	result := &PreviewResult{
		OrderID:          orderID,
		OrderNo:          order.OrderNo,
		ProjectName:      projectName,
		ComponentCount:   len(compRows),
		MaterialCount:    len(matRows),
		Matched:          make([]*ImportRow, 0, len(matRows)),
		AutoCreate:       make([]*AutoCreateItem, 0),
		ErrorRows:        make([]*ImportRow, 0),
		ComponentPreview: make([]*ImportRow, 0, 20),
	}
	for _, r := range compRows {
		result.ComponentWeight += r.TotalWeight
		if len(r.Errors) > 0 {
			result.ErrorRows = append(result.ErrorRows, r)
		}
		if len(result.ComponentPreview) < 20 {
			result.ComponentPreview = append(result.ComponentPreview, r)
		}
	}
	for _, r := range matRows {
		result.MaterialWeight += r.TotalWeight
		if len(r.Errors) > 0 {
			result.ErrorRows = append(result.ErrorRows, r)
			continue
		}
		m := h.matchMaterial(r.Spec, r.Material, r.Name)
		if m.Matched {
			r.Code = m.MaterialCode
			r.Name = m.MaterialName
			result.Matched = append(result.Matched, r)
		} else {
			result.AutoCreate = append(result.AutoCreate, &AutoCreateItem{
				Name: r.Name, Spec: r.Spec, Material: r.Material, Unit: r.Unit,
				Category: r.Name, Qty: r.Qty, TotalWeight: r.TotalWeight,
			})
		}
	}
	if result.ComponentWeight > 0 {
		result.WeightDiff = result.ComponentWeight - result.MaterialWeight
		result.WeightDiffPct = result.WeightDiff / result.ComponentWeight * 100
	}
	response.Success(c, result)
}

func mustOpen(fh *multipart.FileHeader) io.Reader {
	f, err := fh.Open()
	if err != nil {
		return strings.NewReader("")
	}
	return f
}

// ---------- 确认导入 ----------

// genBomNo 生成 BOM 单号 BOM-YYYYMMDD-序号
func (h *BomImportHandler) genBomNo() string {
	date := time.Now().Format("20060102")
	prefix := "BOM-" + date + "-"
	var maxNo string
	h.db.Model(&pm.BomList{}).Where("bom_no LIKE ?", prefix+"%").Order("bom_no DESC").Limit(1).Pluck("bom_no", &maxNo)
	seq := 1
	if len(maxNo) >= len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%03d", prefix, seq)
}

// materialCodeSeq 同秒内建码序号（原子自增），避免批量建码时随机数撞 uk_material_code
var materialCodeSeq uint64

// displayName 取用户中文昵称（bff_user.nick_name），查不到时回退账号
func (h *BomImportHandler) displayName(uid int64, username string) string {
	var nick string
	q := h.db.Table("bff_user").Select("nick_name")
	if uid > 0 {
		q = q.Where("id = ?", uid)
	} else {
		q = q.Where("username = ?", username)
	}
	q.Limit(1).Scan(&nick)
	if nick == "" {
		return username
	}
	return nick
}

// genMaterialCode 自动建码 M+yyyyMMddHHmmss+4位序号
func genMaterialCode() string {
	seq := atomic.AddUint64(&materialCodeSeq, 1) % 10000
	return fmt.Sprintf("M%s%04d", time.Now().Format("20060102150405"), seq)
}

// isMaterialCodeDuplicate 判断是否为物料编码唯一键冲突
func isMaterialCodeDuplicate(err error) bool {
	return err != nil && strings.Contains(err.Error(), "uk_material_code")
}

func (h *BomImportHandler) Confirm(c *gin.Context) {
	orderID, _ := strconv.ParseInt(c.PostForm("orderId"), 10, 64)
	if orderID <= 0 {
		response.BadRequest(c, "orderId 参数不能为空")
		return
	}
	compFile, err := c.FormFile("componentFile")
	if err != nil {
		response.BadRequest(c, "缺少构件清单文件 componentFile")
		return
	}
	matFile, err := c.FormFile("materialFile")
	if err != nil {
		response.BadRequest(c, "缺少提料单文件 materialFile")
		return
	}
	compRows, _, _, err := parseComponentFile(mustOpen(compFile), compFile.Filename)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	matRows, projectName, err := parseMaterialFile(mustOpen(matFile), matFile.Filename)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	// 过滤解析失败行
	validComp := compRows[:0]
	for _, r := range compRows {
		if len(r.Errors) == 0 {
			validComp = append(validComp, r)
		}
	}
	validMat := matRows[:0]
	for _, r := range matRows {
		if len(r.Errors) == 0 {
			validMat = append(validMat, r)
		}
	}
	if len(validComp) == 0 && len(validMat) == 0 {
		response.Error(c, 500, "两个文件均无有效数据行")
		return
	}

	uid, uname := currentUser(c)
	// 导入即生效：技术员/审核人都写中文昵称，账号仅留在 create_by 做审计
	operatorName := h.displayName(uid, uname)
	now := time.Now()

	tx := h.db.Begin()
	if tx.Error != nil {
		response.ServerError(c, "事务开启失败")
		return
	}
	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
			panic(r)
		}
	}()

	// 1. 查询生产订单：冗余订单号到 BOM（列表/详情展示用）
	// 订单状态/has_bom 联动在事务末尾统一执行（syncOrderBomState）
	var order pm.ProductionOrder
	if err := tx.First(&order, orderID).Error; err != nil {
		tx.Rollback()
		response.Error(c, 500, "生产订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		tx.Rollback()
		response.Forbidden(c, "无权操作该生产订单")
		return
	}

	// 导入即生效：同一订单只允许一份生效 BOM，已有则拒绝，避免构件数/理论总重翻倍
	var existing struct {
		ID    int64  `gorm:"column:id"`
		BomNo string `gorm:"column:bom_no"`
	}
	if err := tx.Table("t_bom_list").
		Where("production_order_id = ? AND status = '2' AND del_flag = '0'", orderID).
		Order("id DESC").Limit(1).Scan(&existing).Error; err != nil {
		tx.Rollback()
		response.ServerError(c, "校验生效 BOM 失败: "+err.Error())
		return
	}
	if existing.ID > 0 {
		tx.Rollback()
		response.Error(c, 409, "该生产订单已存在生效 BOM "+existing.BomNo+"，请先驳回或删除后再导入")
		return
	}

	// 2. 创建 BOM 头（导入即审核通过，审核人记为导入人）
	bom := pm.BomList{
		TenantID:          tenant.BodyTenantID(c, 0),
		BomNo:             h.genBomNo(),
		ProductionOrderID: orderID,
		ProductionOrderNo: order.OrderNo,
		ProjectName:       projectName,
		SourceFiles:       compFile.Filename + " / " + matFile.Filename,
		TechnicianID:      uid,
		TechnicianName:    operatorName,
		TotalItems:        len(validComp) + len(validMat),
		Status:            "2",
		ReviewerID:        uid,
		ReviewerName:      operatorName,
		ReviewTime:        &now,
		ReviewRemark:      "Excel 导入自动生效",
		CreateBy:          uname,
		CreateTime:        now,
		UpdateTime:        now,
	}
	if err := tx.Create(&bom).Error; err != nil {
		tx.Rollback()
		response.ServerError(c, "创建 BOM 失败: "+err.Error())
		return
	}

	// 3. 构件行（detail_type=1）
	for _, r := range validComp {
		d := pm.BomDetail{
			BomID:              bom.ID,
			DetailType:         "1",
			MaterialCode:       r.Code,
			ProductName:        r.Code,
			Specification:      r.Spec,
			MaterialType:       r.Material,
			Length:             r.Length,
			Unit:               r.Unit,
			Category:           "构件",
			RequiredQuantity:   r.Qty,
			UnitWeight:         r.UnitWeight,
			TotalWeight:        r.TotalWeight,
			ConstructionStatus: "PENDING",
			Remark:             r.Remark,
			SortOrder:          r.LineNo,
		}
		if err := tx.Create(&d).Error; err != nil {
			tx.Rollback()
			response.ServerError(c, "构件明细写入失败: "+err.Error())
			return
		}
		// 写入初始流转记录（PENDING 起点），保证流转历史有据可查
		if err := tx.Create(&pm.BomDetailProgress{
			BomDetailID:  d.ID,
			FromStatus:   "",
			ToStatus:     "PENDING",
			OperatorID:   uid,
			OperatorName: uname,
			OperateTime:  now,
			Remark:       "BOM清单导入",
		}).Error; err != nil {
			tx.Rollback()
			response.ServerError(c, "构件流转记录写入失败: "+err.Error())
			return
		}
	}

	// 4. 原料行（detail_type=2）：匹配物料 / 自动建码
	type matEntry struct {
		row          *ImportRow
		materialID   int64
		materialCode string
		materialName string
	}
	entries := make([]matEntry, 0, len(validMat))
	autoCreated := 0
	for _, r := range validMat {
		m := h.matchMaterial(r.Spec, r.Material, r.Name)
		if !m.Matched {
			// 自动建码：先插入，再按编码取回自增 ID；名称空时用规格兜底
			matName := r.Name
			if matName == "" {
				matName = r.Spec
			}
			mat := map[string]interface{}{
				"tenant_id":     order.TenantID,
				"material_name": matName,
				"category_name": matName,
				"specification": r.Spec,
				"material_type": r.Material,
				"unit":          r.Unit,
				"status":        "0",
				"create_by":     uname,
				"create_time":   now,
				"update_time":   now,
			}
			var code string
			var createErr error
			// 唯一键冲突时重新取码重试（同秒批量建码的兜底）
			for attempt := 0; attempt < 5; attempt++ {
				code = genMaterialCode()
				mat["material_code"] = code
				if createErr = tx.Table("t_material").Create(mat).Error; createErr == nil {
					break
				}
				if !isMaterialCodeDuplicate(createErr) {
					break
				}
			}
			if createErr != nil {
				tx.Rollback()
				response.ServerError(c, "物料自动建码失败: "+createErr.Error())
				return
			}
			var mid int64
			if err := tx.Table("t_material").Where("material_code = ?", code).Pluck("id", &mid).Error; err != nil || mid == 0 {
				tx.Rollback()
				response.ServerError(c, "物料自动建码后查询失败")
				return
			}
			autoCreated++
			m = materialMatchResult{MaterialID: mid, MaterialCode: code, MaterialName: matName, Matched: true}
		}
		entries = append(entries, matEntry{row: r, materialID: m.MaterialID, materialCode: m.MaterialCode, materialName: m.MaterialName})
	}
	for _, e := range entries {
		r := e.row
		d := pm.BomDetail{
			BomID:            bom.ID,
			DetailType:       "2",
			MaterialCode:     e.materialCode,
			ProductID:        e.materialID,
			ProductName:      e.materialName,
			Specification:    r.Spec,
			MaterialType:     r.Material,
			Length:           r.Length,
			Unit:             r.Unit,
			Category:         r.Name,
			RequiredQuantity: r.Qty,
			TotalWeight:      r.TotalWeight,
			Remark:           r.Remark,
			SortOrder:        r.LineNo,
		}
		if err := tx.Create(&d).Error; err != nil {
			tx.Rollback()
			response.ServerError(c, "原料明细写入失败: "+err.Error())
			return
		}
	}

	// 5. 构件-原料关联（规格归一化匹配）
	compSpecs := make(map[string]int64) // 归一化规格 → 构件明细ID
	var comps []pm.BomDetail
	tx.Where("bom_id = ? AND detail_type = '1'", bom.ID).Find(&comps)
	for _, d := range comps {
		compSpecs[normalizeSpec(d.Specification)] = d.ID
	}
	for _, e := range entries {
		compID, ok := compSpecs[normalizeSpec(e.row.Spec)]
		if !ok {
			continue
		}
		link := pm.BomComponentMaterial{
			BomID:         bom.ID,
			ComponentID:   compID,
			MaterialID:    e.materialID,
			MaterialCode:  e.materialCode,
			Specification: e.row.Spec,
			MaterialType:  e.row.Material,
			Unit:          e.row.Unit,
			Quantity:      e.row.Qty,
			CreateTime:    now,
		}
		// 补齐构件编号
		for _, d := range comps {
			if d.ID == compID {
				link.ComponentCode = d.MaterialCode
				break
			}
		}
		if err := tx.Create(&link).Error; err != nil {
			tx.Rollback()
			response.ServerError(c, "构件-原料关联写入失败: "+err.Error())
			return
		}
	}

	// 6. 汇总更新
	// 导入文件（构件清单/提料单）没有金额列，金额保持 0；
	// 早期把构件总重累加写进 total_amount，导致 BOM 列表金额实际是重量，不能再沿用。
	tx.Model(&pm.BomList{}).Where("id = ?", bom.ID).Updates(map[string]interface{}{
		"total_amount": 0,
		"total_items":  len(validComp) + len(validMat),
	})
	// 7. 导入成功后订单状态自动联动：待传BOM清单(0) -> 已审核(3)、has_bom=2，生产数量同步为构件总吨数
	syncOrderBomState(tx, orderID)
	if err := tx.Commit().Error; err != nil {
		response.ServerError(c, "提交事务失败: "+err.Error())
		return
	}
	response.Success(c, gin.H{
		"bomId":            bom.ID,
		"bomNo":            bom.BomNo,
		"projectName":      projectName,
		"componentCount":   len(validComp),
		"materialCount":    len(validMat),
		"autoCreatedCount": autoCreated,
	})
}
