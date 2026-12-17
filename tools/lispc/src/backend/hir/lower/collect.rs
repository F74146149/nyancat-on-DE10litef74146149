//! Pass 1：收集頂層名字。

use super::*;
use crate::frontend::ast::TopLevel;

impl<'src> Lowerer<'src> {
    /// Pass 1：收集頂層名字
    pub fn collect(&mut self, tops: &[TopLevel<'src>]) {
        let (mut ng, mut nf, mut ne) = (0u32, 0u32, 0u32);
        for top in tops {
            // ID 一定要照順序配，就算名字重複也配
            // 這樣 pass 2 照同樣順序 push，索引就會對齊
            let (name, item) = match top {
                TopLevel::GlobalDef { name, .. } => {
                    ng += 1;
                    (*name, Item::Global(GlobalId(ng - 1)))
                }
                TopLevel::FunDef { name, params, .. } => {
                    nf += 1;
                    self.func_arity.push(params.len());
                    (*name, Item::Func(FuncId(nf - 1)))
                }
                TopLevel::ExternDef { name, params, .. } => {
                    ne += 1;
                    self.extern_arity.push(params.len());
                    (*name, Item::Extern(ExternId(ne - 1)))
                }
                TopLevel::Error => continue,
            };
            let (text, span) = name;
            if let Some(&(_, first)) = self.items.get(text) {
                self.error(
                    span,
                    format!("`{text}` is defined multiple times, first appeared at {first:?}"),
                );
            } else if !PrimOpKind::is_builtin_name(text) {
                self.items.insert(text, (item, span));
            } else {
                self.items.insert(text, (item, span));
                self.error(
                    span,
                    format!("builtin operation `{text}` cannot be used as a name"),
                );
            }
        }
    }
}
