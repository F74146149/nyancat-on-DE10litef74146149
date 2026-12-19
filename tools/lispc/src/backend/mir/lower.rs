use std::collections::HashMap;

use chumsky::span::SimpleSpan;

use super::{Block, BlockId, Callee, Func, Inst, LetVarId, Operand, Program, TempId, Term, Var};
use crate::{
    backend::hir::{self, Expr, ExprKind, FuncDef, FuncId, GlobalId, Lambda, LocalId, PrimOpKind},
    frontend::ast::Span,
};

// ============================================================
// 程式層級：管理所有 Func（包括 lift 出來的 lambda）
// ============================================================

pub struct Lowerer {
    /// 索引 = FuncId；None = 已經佔了 id，但還沒做完
    funcs: Vec<Option<Func>>,
}

impl Lowerer {
    /// 先佔一個 FuncId
    fn reserve(&mut self) -> FuncId {
        let id = FuncId(self.funcs.len() as u32);
        self.funcs.push(None);
        id
    }
}

// ============================================================
// 函式層級：一次 lower 一個 Func
// ============================================================

/// 一個 local 在目前這個函式裡放在哪裡
#[derive(Clone, Copy)]
enum Binding {
    Var(Var),
    /// named let 的名字，在它自己的 lambda 裡面
    SelfFn,
}

/// 建構中的 block：還不知道怎麼結束，所以 term 是 Option
struct BlockBuf {
    params: Vec<TempId>,
    insts: Vec<Inst>,
    term: Option<Term>,
}

pub struct FnBuilder<'a> {
    lw: &'a mut Lowerer,
    name: String,
    /// 目前這個函式的 FuncId；init 函式沒有
    self_id: Option<FuncId>,
    /// 重建自己的 closure 時要讀幾個 cap
    n_caps: u32,
    /// 這個函式裡第幾個 lambda（取名字用）
    n_lambdas: u32,
    env: HashMap<LocalId, Binding>,
    /// 索引 = BlockId
    blocks: Vec<BlockBuf>,
    /// 現在往哪個 block 寫
    cur: BlockId,
    n_temps: u32,
    n_lets: u32,
}

// ---------- 第 1 步：block、temp、let 格子 ----------

impl<'a> FnBuilder<'a> {
    pub fn new(lw: &'a mut Lowerer, self_id: Option<FuncId>, name: String) -> Self {
        let mut b = FnBuilder {
            lw,
            name,
            self_id,
            n_caps: 0,
            n_lambdas: 0,
            env: HashMap::new(),
            blocks: Vec::new(),
            cur: BlockId(0),
            n_temps: 0,
            n_lets: 0,
        };
        // entry 一定是 bb0
        let (entry, _) = b.new_block(0);
        b.cur = entry;
        b
    }

    fn temp(&mut self) -> TempId {
        let t = TempId(self.n_temps);
        self.n_temps += 1;
        t
    }

    fn new_let(&mut self) -> LetVarId {
        let v = LetVarId(self.n_lets);
        self.n_lets += 1;
        v
    }

    /// 開一個新的 block，但「不」切換過去
    fn new_block(&mut self, n_params: usize) -> (BlockId, Vec<TempId>) {
        let id = BlockId(self.blocks.len() as u32);
        // block 參數也是 temp，所以也算進 n_temps
        let params: Vec<TempId> = (0..n_params).map(|_| self.temp()).collect();
        self.blocks.push(BlockBuf {
            params: params.clone(),
            insts: Vec::new(),
            term: None,
        });
        (id, params)
    }

    fn switch_to(&mut self, b: BlockId) {
        self.cur = b;
    }

    fn emit(&mut self, inst: Inst) {
        let cur = self.cur;
        let b = &mut self.blocks[cur.idx()];
        assert!(
            b.term.is_none(),
            "bb{} is ended which cannot append instructions more",
            cur.0
        );
        b.insts.push(inst);
    }

    fn terminate(&mut self, term: Term) {
        let cur = self.cur;
        let b = &mut self.blocks[cur.idx()];
        assert!(b.term.is_none(), "bb{} is ended twice", cur.0);
        b.term = Some(term);
    }

    pub fn finish(self, span: Span, n_args: u8) -> Func {
        let blocks = self
            .blocks
            .into_iter()
            .enumerate()
            .map(|(i, b)| Block {
                params: b.params,
                insts: b.insts,
                term: b.term.unwrap_or_else(|| panic!("bb{i} have no term")),
            })
            .collect();

        Func {
            name: self.name,
            span,
            n_args,
            n_lets: self.n_lets,
            n_temps: self.n_temps,
            blocks,
            entry: BlockId(0),
        }
    }
}

// ---------- 第 2 步：env ----------

impl FnBuilder<'_> {
    fn bind(&mut self, l: LocalId, b: Binding) {
        let old = self.env.insert(l, b);
        debug_assert!(old.is_none(), "{l:?} is bound twice");
    }

    fn lookup(&self, l: LocalId) -> Binding {
        *self
            .env
            .get(&l)
            .unwrap_or_else(|| panic!("{l:?} has no binding"))
    }

    /// 每次讀都要 ReadVar 到一個新的 temp
    fn read_local(&mut self, l: LocalId) -> Operand {
        match self.lookup(l) {
            Binding::Var(var) => {
                let dst = self.temp();
                self.emit(Inst::ReadVar { dst, var });
                Operand::Temp(dst)
            }
            Binding::SelfFn => self.self_closure(),
        }
    }

    /// 用自己的 caps 重建一個一樣的 closure（named let 的名字被當成值用時）
    fn self_closure(&mut self) -> Operand {
        let caps = (0..self.n_caps)
            .map(|i| {
                let dst = self.temp();
                self.emit(Inst::ReadVar {
                    dst,
                    var: Var::Cap(i),
                });
                Operand::Temp(dst)
            })
            .collect();
        let func = self.self_id.expect("SelfFn is only appear in lambda");
        self.make_closure(func, caps)
    }
}

// ---------- 小工具 ----------

impl FnBuilder<'_> {
    fn prim(&mut self, op: PrimOpKind, args: Vec<Operand>) -> Operand {
        let dst = self.temp();
        self.emit(Inst::Prim { dst, op, args });
        Operand::Temp(dst)
    }

    fn make_closure(&mut self, func: FuncId, caps: Vec<Operand>) -> Operand {
        let dst = self.temp();
        self.emit(Inst::MakeClosure { dst, func, caps }); // caps 空 = pushnil
        Operand::Temp(dst)
    }
}

// ---------- value：結果當成值用 ----------

impl FnBuilder<'_> {
    pub fn value(&mut self, e: &Expr) -> Operand {
        match &e.kind {
            // 常數直接變成 Operand，不產生指令
            ExprKind::Int(n) => Operand::Int(*n),
            ExprKind::Nil => Operand::Nil,
            ExprKind::True => Operand::True,
            ExprKind::Char(c) => Operand::Char(*c),

            // 變數
            ExprKind::Local(l) => self.read_local(*l),
            ExprKind::Global(g) => {
                let dst = self.temp();
                self.emit(Inst::ReadGlobal { dst, g: *g });
                Operand::Temp(dst)
            }
            ExprKind::Func(f) => self.make_closure(*f, Vec::new()),
            ExprKind::Extern(_) => unreachable!(
                "extern cannot be passed as value, which should be handled in semantic checks"
            ),

            // 寫入
            ExprKind::SetLocal(l, v) => {
                let val = self.value(v); // 先算右邊
                let Binding::Var(var) = self.lookup(*l) else {
                    unreachable!("cannot set! on named let's name");
                };
                assert!(
                    !matches!(var, Var::Cap(_)),
                    "{l:?} is captured and then be set!, assignment conversion should turn into box"
                );
                self.emit(Inst::WriteVar { var, val });
                Operand::Nil
            }
            ExprKind::SetGlobal(g, v) => {
                let val = self.value(v);
                self.emit(Inst::WriteGlobal { g: *g, val });
                Operand::Nil
            }

            // 控制流程
            ExprKind::If(c, t, f) => self.if_value(c, t, f),
            ExprKind::While(c, b) => self.while_loop(c, b),

            // 直線程式碼
            ExprKind::Seq(es) => match es.split_last() {
                Some((last, init)) => {
                    for x in init {
                        self.value(x); // 結果丟掉，但指令還是要產生
                    }
                    self.value(last)
                }
                None => Operand::Nil,
            },
            ExprKind::Let(binds, body) => {
                self.bind_lets(binds);
                self.value(body)
            }
            ExprKind::LetWord(hi, lo, addr, body) => {
                self.let_word(*hi, *lo, addr);
                self.value(body)
            }
            ExprKind::PrimOp(op, args) => {
                // make-vector 先照原樣留著，之後的 pass 會改寫
                let args = args.iter().map(|a| self.value(a)).collect();
                self.prim(*op, args)
            }

            // lambda
            ExprKind::Lambda(lam) => self.lambda(lam, e.span, None),
            ExprKind::LetRec(n, lam, body) => {
                self.letrec(*n, lam, e.span);
                self.value(body)
            }

            // 呼叫
            ExprKind::Call(f, args) => {
                let (callee, args) = self.call_parts(f, args);
                let dst = self.temp();
                self.emit(Inst::Call { dst, callee, args });
                Operand::Temp(dst)
            }

            // box：用 cons cell，值放在 car
            ExprKind::BoxNew(v) => {
                let v = self.value(v);
                self.prim(PrimOpKind::Cons, vec![v, Operand::Nil])
            }
            ExprKind::BoxGet(l) => {
                let b = self.read_local(*l);
                self.prim(PrimOpKind::Car, vec![b])
            }
            ExprKind::BoxSet(l, v) => {
                let b = self.read_local(*l);
                let v = self.value(v);
                self.prim(PrimOpKind::SetCar, vec![b, v]);
                Operand::Nil
            }

            ExprKind::Error => unreachable!(" HIR with errors should not entering lowering phase"),
        }
    }
}

// ---------- tail：結果就是這個函式的回傳值 ----------

impl FnBuilder<'_> {
    pub fn tail(&mut self, e: &Expr) {
        match &e.kind {
            ExprKind::If(c, t, f) => {
                let c = self.value(c);
                let (then_bb, _) = self.new_block(0);
                let (else_bb, _) = self.new_block(0);
                self.terminate(Term::Branch(c, then_bb, else_bb)); // #nil → else

                self.switch_to(then_bb);
                self.tail(t);

                self.switch_to(else_bb);
                self.tail(f);
                // 不需要 join block
            }
            ExprKind::Seq(es) if !es.is_empty() => {
                let (last, init) = es.split_last().unwrap();
                for x in init {
                    self.value(x);
                }
                self.tail(last); // 只有最後一個用 tail
            }
            ExprKind::Let(binds, body) => {
                self.bind_lets(binds);
                self.tail(body);
            }
            ExprKind::LetWord(hi, lo, addr, body) => {
                self.let_word(*hi, *lo, addr);
                self.tail(body);
            }
            ExprKind::LetRec(n, lam, body) => {
                self.letrec(*n, lam, e.span);
                self.tail(body);
            }
            ExprKind::Call(f, args) => {
                let (callee, args) = self.call_parts(f, args);
                self.terminate(Term::TailCall(callee, args));
            }
            _ => {
                let v = self.value(e);
                self.terminate(Term::Return(v));
            }
        }
    }
}

// ---------- 第 3 步：let ----------

impl FnBuilder<'_> {
    fn bind_lets(&mut self, binds: &[(LocalId, Expr)]) {
        // LocalId 全程式唯一，init 不可能用到這些新名字，所以算一個寫一個
        for (l, init) in binds {
            let val = self.value(init);
            let slot = self.new_let();
            self.emit(Inst::WriteVar {
                var: Var::Let(slot),
                val,
            });
            self.bind(*l, Binding::Var(Var::Let(slot)));
        }
    }

    fn let_word(&mut self, hi: LocalId, lo: LocalId, addr: &Expr) {
        let addr = self.value(addr);
        let (h, l) = (self.new_let(), self.new_let());
        self.emit(Inst::LetWord { hi: h, lo: l, addr });
        self.bind(hi, Binding::Var(Var::Let(h)));
        self.bind(lo, Binding::Var(Var::Let(l)));
    }
}

// ---------- 第 4 步：呼叫 ----------

impl FnBuilder<'_> {
    fn call_parts(&mut self, f: &Expr, args: &[Expr]) -> (Callee, Vec<Operand>) {
        // 先算參數：**從右到左**
        let mut args: Vec<_> = args.iter().rev().map(|a| self.value(a)).collect();
        args.reverse();
        // 再決定 callee
        let callee = match &f.kind {
            ExprKind::Func(id) if Some(*id) == self.self_id => Callee::SelfFn,
            ExprKind::Func(id) => Callee::Func(*id),
            ExprKind::Extern(id) => Callee::Extern(*id),
            ExprKind::Local(l) if matches!(self.env.get(l), Some(Binding::SelfFn)) => {
                Callee::SelfFn
            }
            _ => Callee::Closure(self.value(f)),
        };
        (callee, args)
    }
}

// ---------- 第 5 步：if、while ----------

impl FnBuilder<'_> {
    fn if_value(&mut self, c: &Expr, t: &Expr, f: &Expr) -> Operand {
        let c = self.value(c);
        let (then_bb, _) = self.new_block(0);
        let (else_bb, _) = self.new_block(0);
        let (join_bb, ps) = self.new_block(1); // 一個參數：if 的結果
        self.terminate(Term::Branch(c, then_bb, else_bb));

        self.switch_to(then_bb);
        let v = self.value(t);
        self.terminate(Term::Jump(join_bb, vec![v])); // 結束的是「目前的」block

        self.switch_to(else_bb);
        let v = self.value(f);
        self.terminate(Term::Jump(join_bb, vec![v]));

        self.switch_to(join_bb);
        Operand::Temp(ps[0])
    }

    fn while_loop(&mut self, c: &Expr, body: &Expr) -> Operand {
        let (head, _) = self.new_block(0);
        let (body_bb, _) = self.new_block(0);
        let (exit, _) = self.new_block(0);
        self.terminate(Term::Jump(head, vec![]));

        self.switch_to(head);
        let c = self.value(c);
        self.terminate(Term::Branch(c, body_bb, exit));

        self.switch_to(body_bb);
        self.value(body); // 結果丟掉
        self.terminate(Term::Jump(head, vec![])); // 回到 head 重新算條件

        self.switch_to(exit);
        Operand::Nil
    }
}

// ---------- 第 6 步：lambda、named let ----------

impl FnBuilder<'_> {
    fn lambda(&mut self, lam: &Lambda, span: Span, self_name: Option<LocalId>) -> Operand {
        // (1) 先佔 FuncId：lower body 時就要知道自己的 id（SelfFn 用）
        let id = self.lw.reserve();

        // named let 的名字不放進 cap，裡面用 SelfFn 處理。
        // 外層讀 caps 和內層綁 Cap(i) 都用這個列表，編號才對得上。
        let caps: Vec<LocalId> = lam
            .captures
            .iter()
            .copied()
            .filter(|c| Some(*c) != self_name)
            .collect();

        // (2) 在「外層」讀出每個被捕獲的值
        let cap_ops = caps.iter().map(|c| self.read_local(*c)).collect();

        // (3) lower lambda 的 body，變成一個新的 Func
        let name = format!("{}$lambda{}", self.name, self.n_lambdas);
        self.n_lambdas += 1;
        let func = build_func(
            &mut *self.lw,
            id,
            name,
            span,
            &lam.params,
            &caps,
            self_name,
            &lam.body,
        );
        self.lw.funcs[id.idx()] = Some(func);

        // (4) 在外層建 closure
        self.make_closure(id, cap_ops)
    }

    fn letrec(&mut self, name: LocalId, lam: &Lambda, span: Span) {
        let clo = self.lambda(lam, span, Some(name));
        let slot = self.new_let();
        self.emit(Inst::WriteVar {
            var: Var::Let(slot),
            val: clo,
        });
        // 外層的 loop 是普通的 let；lambda 裡的 loop 是 SelfFn（不同的 env）
        self.bind(name, Binding::Var(Var::Let(slot)));
    }
}

// ============================================================
// 把一個函式 lower 成 Func
// ============================================================

/// 頂層函式和 lambda 共用：頂層函式的 caps 是空的、self_name 是 None
#[allow(clippy::too_many_arguments)]
fn build_func(
    lw: &mut Lowerer,
    id: FuncId,
    name: String,
    span: Span,
    params: &[LocalId],
    caps: &[LocalId],
    self_name: Option<LocalId>,
    body: &Expr,
) -> Func {
    // 參數個數在 semantic 就檢查了
    let n_args = u8::try_from(params.len()).expect("參數超過 255 個");

    let mut b = FnBuilder::new(lw, Some(id), name);
    b.n_caps = caps.len() as u32;
    for (i, p) in params.iter().enumerate() {
        b.bind(*p, Binding::Var(Var::Arg(i as u8)));
    }
    for (i, c) in caps.iter().enumerate() {
        b.bind(*c, Binding::Var(Var::Cap(i as u32)));
    }
    if let Some(n) = self_name {
        b.bind(n, Binding::SelfFn);
    }
    b.tail(body);
    b.finish(span, n_args)
}

pub fn lower_func(lw: &mut Lowerer, id: FuncId, def: &FuncDef) -> Func {
    build_func(
        lw,
        id,
        def.name.to_string(),
        def.span,
        &def.params,
        &[],
        None,
        &def.body,
    )
}

/// 設定全域變數初始值的函式：照順序算出每個 init，寫進 global
fn lower_init(lw: &mut Lowerer, globals: &[hir::GlobalDef], span: Span) -> Func {
    let mut b = FnBuilder::new(lw, None, "$init".to_string());
    for (i, g) in globals.iter().enumerate() {
        let val = b.value(&g.init);
        b.emit(Inst::WriteGlobal {
            g: GlobalId(i as u32),
            val,
        });
    }
    b.terminate(Term::Return(Operand::Nil));
    b.finish(span, 0)
}

// ============================================================
// 整個程式
// ============================================================

/// `init_span`：給 init 函式用的 span（例如整個檔案的範圍）
pub fn lower_program<'src>(hir: hir::Program<'src>) -> Program<'src> {
    let hir::Program {
        globals,
        funcs,
        externs,
        locals: _,
    } = hir;

    // 先放 N 個 None，HIR 的函式佔住 0..N；lift 出來的 lambda 從 N 開始
    let mut lw = Lowerer {
        funcs: (0..funcs.len()).map(|_| None).collect(),
    };

    for (i, def) in funcs.iter().enumerate() {
        let f = lower_func(&mut lw, FuncId(i as u32), def);
        lw.funcs[i] = Some(f);
    }

    let init_span = SimpleSpan::from(0..0);
    let init = lower_init(&mut lw, &globals, init_span);

    let funcs = lw
        .funcs
        .into_iter()
        .enumerate()
        .map(|(i, f)| f.unwrap_or_else(|| panic!("FuncId({i}) is not filled")))
        .collect();

    Program {
        funcs,
        init,
        n_globals: globals.len() as u32,
        externs,
    }
}
