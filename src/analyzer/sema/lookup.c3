module analyzer::sema::lookup;

import analyzer::core;
import analyzer::core::arch;
import analyzer::core::constants;

fn void Lookup.init(&self, Allocator alloc, Target target)
{
	self.arena.init(alloc, 4096);
	self.types.init(&self.arena);
	self.target = target;

	init_builtin_types(self);
}

fn void Lookup.free(&self) => self.arena.free();

fn void init_builtin_types(Lookup* lookup)
{
	foreach (pt : PrimitiveType::values)
	{
		if (pt.kind == COMPILE_TIME) continue;
		char bytes = pt.size ? (char)pt.size : arch::ptr_size(lookup.target.arch);
		BitSizes bits = core::int_to_bit_size((sz)bytes * 8);

		Type* type = alloc::new(&lookup.arena, Type);
		type.name = pt.name.copy(&lookup.arena);
		type.kind = pt.type_kind;
		type.data.builtin.bitsize = bits.ordinal;
		type.data.builtin.bytesize = bytes;

		AlignData align = pt.kind == FLOAT ? lookup.target.layout.floats[bits.ordinal] : lookup.target.layout.integers[bits.ordinal];
		type.data.builtin.abi_alignment = align.align > 0 ? (char)align.align : bytes;
		type.data.builtin.pref_alignment = align.pref_align > 0 ? (char)align.pref_align : bytes;

		lookup.types.set(type.name, type);
	}
}

fn Type*? get_type_by_name(Lookup* lookup, String name)
{
	if (name.len == 0) return NOT_FOUND~;
	return lookup.types.get(name);
}
