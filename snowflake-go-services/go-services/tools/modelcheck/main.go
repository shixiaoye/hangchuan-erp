package main

// 服务合并前置分析：把各 model 包的结构体、字段、列名、TableName 解析出来，
// 找出 1) 跨包重名类型 2) 多个类型映射同一张表 3) 同表但字段/列定义漂移。
// 只读不改，输出冲突清单。
//
// 命名约定：以 View 结尾的结构体视为“有意的只读投影”，不进 A/B 冲突统计，
// 而是单独列在 V 段（豁免可见、不隐身）。

import (
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

type Field struct {
	Name string
	Col  string // gorm column，缺省按驼峰转下划线不做推断，只记录显式声明
	Tag  string // 完整 gorm tag，便于比较约束差异
	Type string
}

type Struct struct {
	Pkg   string
	File  string
	Name  string
	Table string
	Flds  []Field
}

func (s *Struct) fieldMap() map[string]Field {
	m := make(map[string]Field, len(s.Flds))
	for _, f := range s.Flds {
		m[f.Name] = f
	}
	return m
}

func main() {
	dirs := []string{"common/model"}
	entries, _ := os.ReadDir("services")
	for _, e := range entries {
		if e.IsDir() {
			if _, err := os.Stat(filepath.Join("services", e.Name(), "model")); err == nil {
				dirs = append(dirs, filepath.Join("services", e.Name(), "model"))
			}
		}
	}

	var all []*Struct
	fset := token.NewFileSet()
	for _, d := range dirs {
		filepath.Walk(d, func(p string, info os.FileInfo, err error) error {
			if err != nil || info.IsDir() || !strings.HasSuffix(p, ".go") {
				return nil
			}
			f, perr := parser.ParseFile(fset, p, nil, 0)
			if perr != nil {
				return nil
			}
			pkg := f.Name.Name
			// TableName() 方法：receiver 类型 -> 返回的字符串字面量
			tables := map[string]string{}
			ast.Inspect(f, func(n ast.Node) bool {
				fd, ok := n.(*ast.FuncDecl)
				if !ok || fd.Recv == nil || fd.Name.Name != "TableName" {
					return true
				}
				rt := exprString(fd.Recv.List[0].Type)
				if blk := fd.Body; len(blk.List) == 1 {
					if rs, ok := blk.List[0].(*ast.ReturnStmt); ok && len(rs.Results) == 1 {
						if bl, ok := rs.Results[0].(*ast.BasicLit); ok {
							tables[rt] = strings.Trim(bl.Value, `"`)
						}
					}
				}
				return true
			})
			ast.Inspect(f, func(n ast.Node) bool {
				td, ok := n.(*ast.TypeSpec)
				if !ok {
					return true
				}
				st, ok := td.Type.(*ast.StructType)
				if !ok {
					return true
				}
				s := &Struct{Pkg: pkg, File: p, Name: td.Name.Name, Table: tables[td.Name.Name]}
				for _, fld := range st.Fields.List {
					if len(fld.Names) == 0 {
						continue // 嵌入字段
					}
					t := exprString(fld.Type)
					tag := ""
					if fld.Tag != nil {
						tag = strings.Trim(fld.Tag.Value, "`")
					}
					col := ""
					for _, part := range strings.Split(tag, ";") {
						if v := strings.TrimPrefix(part, "column:"); v != part {
							col = v
						}
					}
					for _, nm := range fld.Names {
						s.Flds = append(s.Flds, Field{Name: nm.Name, Col: col, Tag: tag, Type: t})
					}
				}
				all = append(all, s)
				return true
			})
			return nil
		})
	}

	byName := map[string][]*Struct{}
	byTable := map[string][]*Struct{}
	// 以 View 结尾的类型是“有意的投影/裁剪结构”（Phase 1 约定），跟权威定义并存是设计而不是冲突，
	// 因此不参与重名/同表判定；但不让它们隐身 —— 单独列一节，顺便提醒“投影只读、写操作必须走权威”。
	var views []*Struct
	for _, s := range all {
		if strings.HasSuffix(s.Name, "View") {
			views = append(views, s)
			continue
		}
		byName[s.Name] = append(byName[s.Name], s)
		if s.Table != "" {
			byTable[s.Table] = append(byTable[s.Table], s)
		}
	}
	sort.Slice(views, func(i, j int) bool {
		if views[i].Name != views[j].Name {
			return views[i].Name < views[j].Name
		}
		return views[i].File < views[j].File
	})

	fmt.Printf("解析结构体 %d 个，覆盖 %d 个包，显式 TableName %d 个，投影豁免 %d 个\n\n",
		len(all), len(dirs), len(byTable), len(views))

	fmt.Println("========== A. 跨包重名类型（合并为同一包时编译直接冲突） ==========")
	var names []string
	for n := range byName {
		if len(byName[n]) > 1 {
			names = append(names, n)
		}
	}
	sort.Strings(names)
	for _, n := range names {
		fmt.Printf("\n[%s]\n", n)
		for _, s := range byName[n] {
			fmt.Printf("   %-12s %-52s 表=%-22s 字段数=%d\n", s.Pkg, s.File, s.Table, len(s.Flds))
		}
		// 同表才叫真冲突，不同表只是撞名
		base := byName[n][0]
		for _, other := range byName[n][1:] {
			if other.Table != base.Table {
				fmt.Printf("   → 表名不同（%s vs %s）：撞名而已，改名即可合并\n", base.Table, other.Table)
				continue
			}
			a, b := base.fieldMap(), other.fieldMap()
			var onlyA, onlyB, diff []string
			for k, v := range a {
				w, ok := b[k]
				if !ok {
					onlyA = append(onlyA, k)
				} else if v.Tag != w.Tag || v.Type != w.Type {
					diff = append(diff, fmt.Sprintf("%s: [%s|%s] vs [%s|%s]", k, v.Type, v.Tag, w.Type, w.Tag))
				}
			}
			for k := range b {
				if _, ok := a[k]; !ok {
					onlyB = append(onlyB, k)
				}
			}
			sort.Strings(onlyA)
			sort.Strings(onlyB)
			sort.Strings(diff)
			fmt.Printf("   → 同表 %s 定义对比 %s(%s) vs %s(%s)：\n", base.Table, base.Pkg, base.File, other.Pkg, other.File)
			if len(onlyA) == 0 && len(onlyB) == 0 && len(diff) == 0 {
				fmt.Printf("      完全等价，可直接去重\n")
			}
			if len(onlyA) > 0 {
				fmt.Printf("      仅前者有: %s\n", strings.Join(onlyA, ", "))
			}
			if len(onlyB) > 0 {
				fmt.Printf("      仅后者有: %s\n", strings.Join(onlyB, ", "))
			}
			for _, d := range diff {
				fmt.Printf("      tag/类型不同: %s\n", d)
			}
		}
	}

	fmt.Println("\n========== B. 多个不同类型映射同一张表（隐式共享数据，合并时要一并处理） ==========")
	var tabs []string
	for t := range byTable {
		if len(byTable[t]) > 1 {
			tabs = append(tabs, t)
		}
	}
	sort.Strings(tabs)
	for _, t := range tabs {
		fmt.Printf("\n[表 %s]\n", t)
		for _, s := range byTable[t] {
			fmt.Printf("   %-12s %-52s %s（字段数 %d）\n", s.Pkg, s.File, s.Name, len(s.Flds))
		}
	}

	fmt.Println("\n========== V. 已豁免的投影类型（*View，与权威定义并存是设计） ==========")
	if len(views) == 0 {
		fmt.Println("   （无）")
	}
	for _, s := range views {
		fmt.Printf("   %-12s %-52s %s → 表=%s（字段数 %d）\n", s.Pkg, s.File, s.Name, s.Table, len(s.Flds))
	}

	fmt.Println("\n========== C. 各包规模与所属服务 ==========")
	pkgs := map[string]int{}
	for _, s := range all {
		pkgs[s.Pkg+" "+s.File]++
	}
	keys := make([]string, 0, len(pkgs))
	for k := range pkgs {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		fmt.Printf("   %-20s %-52s %d 个结构体\n", strings.Fields(k)[0], strings.Fields(k)[1], pkgs[k])
	}
}

func exprString(e ast.Expr) string {
	switch v := e.(type) {
	case *ast.Ident:
		return v.Name
	case *ast.StarExpr:
		return "*" + exprString(v.X)
	case *ast.SelectorExpr:
		return exprString(v.X) + "." + v.Sel.Name
	case *ast.ArrayType:
		return "[]" + exprString(v.Elt)
	case *ast.MapType:
		return "map[" + exprString(v.Key) + "]" + exprString(v.Value)
	}
	return "?"
}
