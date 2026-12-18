module analyzer::sema::lookup;

import analyzer::core;
import analyzer::core::arch;
import analyzer::core::constants;
import std::io;

fn void Lookup.init(&self, Allocator alloc, Target target)
{
	self.arena.init(alloc, 4096);
	self.types.init(&self.arena);
	self.named_types.init(&self.arena);
	self.param_types.init(&self.arena);
	self.constant_types.init(&self.arena);
	self.target = target;

	init_builtin_types(self);
}

fn void Lookup.free(&self) => self.arena.free();

fn void init_builtin_types(Lookup* lookup)
{
	foreach (pt : PrimitiveType::values)
	{
		Type* type = alloc::new(&lookup.arena, Type);
		type.name = pt.name.copy(&lookup.arena);
		type.kind = pt.type_kind;
		lookup.types.set(type.name, type);
		if (pt.kind == COMPILE_TIME) continue;
		char bytes = pt.size ? (char)pt.size : arch::ptr_size(lookup.target.os, lookup.target.arch);
		BitSizes bits = core::int_to_bit_size((sz)bytes * 8);
		type.data.builtin.bitsize = bits.ordinal;
		type.data.builtin.bytesize = bytes;
		AlignData align = pt.kind == FLOAT ? lookup.target.layout.floats[bits.ordinal] : lookup.target.layout.integers[bits.ordinal];
		type.data.builtin.abi_alignment = align.align > 0 ? (char)align.align : bytes;
		type.data.builtin.pref_alignment = align.pref_align > 0 ? (char)align.pref_align : bytes;
	}
	// `String` is a slice: a pointer and a length.
	char ptr = arch::ptr_size(lookup.target.os, lookup.target.arch);
	Type* string = alloc::new(&lookup.arena, Type);
	*string = { .kind = TYPE_STRING, .name = "String" };
	string.data.builtin.bytesize = ptr * 2;
	string.data.builtin.abi_alignment = ptr;
	lookup.types.set(string.name, string);
	lookup.string = string;
}

fn Type*? get_type_by_name(Lookup* lookup, String name)
{
	if (name.len == 0) return NOT_FOUND~;
	return lookup.types.get(name);
}

<*
 The built-in type `pt`.
*>
fn Type* Lookup.builtin(&self, PrimitiveType pt) => self.types.get(pt.name)!!;

<*
 The type declared as `name` whose qualified name is `qname`.
*>
fn Type* Lookup.named(&self, String qname, String name)
{
	if (try found = self.named_types.get(qname)) return found;
	Type* type = alloc::new(&self.arena, Type);
	*type = { .kind = TYPE_NAMED, .name = name.copy(&self.arena), .qname = qname.copy(&self.arena) };
	self.named_types.set(type.qname, type);
	return type;
}

<*
 The struct or union `name` declared inside the named type `outer`.
 @param [&inout] outer
*>
fn Type* Lookup.nested(&self, Type* outer, String name)
{
	Type* type = self.named(string::tformat("%s.%s", outer.qname, name), name);
	type.inner = outer;
	return type;
}

<*
 @param [&inout] t
*>
fn Type* Lookup.pointer_to(&self, Type* t)
{
	if (!t.pointer_to) t.pointer_to = self.make(TYPE_POINTER, t);
	return t.pointer_to;
}

<*
 @param [&inout] t
*>
fn Type* Lookup.slice_of(&self, Type* t)
{
	if (!t.slice_of) t.slice_of = self.make(TYPE_SLICE, t);
	return t.slice_of;
}

<*
 `t?`; an optional type stays as it is.
 @param [&inout] t
*>
fn Type* Lookup.optional_of(&self, Type* t)
{
	if (t.kind == TYPE_OPTIONAL) return t;
	if (!t.optional_of) t.optional_of = self.make(TYPE_OPTIONAL, t);
	return t.optional_of;
}

<*
 @param [&inout] t
*>
fn Type* Lookup.array_of(&self, Type* t, String len) => self.derive(TYPE_ARRAY, t, len, {}, false);

<*
 @param [&inout] t
*>
fn Type* Lookup.vector_of(&self, Type* t, String len) => self.derive(TYPE_VECTOR, t, len, {}, false);

<*
 The instance of the generic type `generic` with `args`.
 @param [&inout] generic
*>
fn Type* Lookup.instance(&self, Type* generic, Type*[] args) => args.len ? self.derive(TYPE_NAMED, generic, "", args, false) : generic;

<*
 @param [&inout] ret
*>
fn Type* Lookup.function(&self, Type* ret, Type*[] params, bool variadic) => self.derive(TYPE_FUNCTION, ret, "", params, variadic);

<*
 The generic parameter `name` declared by `owner`, a module or a declaration.
*>
fn Type* Lookup.generic_param(&self, String owner, String name)
{
	String key = string::tformat("%s %s", owner, name);
	if (try found = self.param_types.get(key)) return found;
	Type* type = alloc::new(&self.arena, Type);
	*type = { .kind = TYPE_GENERIC_PARAM, .name = name.copy(&self.arena), .qname = owner.copy(&self.arena) };
	self.param_types.set(key, type);
	return type;
}

<*
 The constant `text` passed as a generic argument.
*>
fn Type* Lookup.constant(&self, String text)
{
	if (try found = self.constant_types.get(text)) return found;
	Type* type = alloc::new(&self.arena, Type);
	*type = { .kind = TYPE_CONSTANT, .name = text.copy(&self.arena) };
	self.constant_types.set(type.name, type);
	return type;
}

<*
 @param [&in] inner
*>
fn Type* Lookup.make(&self, TypeKind kind, Type* inner)
{
	Type* type = alloc::new(&self.arena, Type);
	*type = { .kind = kind, .inner = inner };
	return type;
}

<*
 The type of `kind` built from `inner` with `len` and `args`, made once.
 @param [&inout] inner
*>
fn Type* Lookup.derive(&self, TypeKind kind, Type* inner, String len, Type*[] args, bool variadic)
{
	for (Type* t = inner.derived; t; t = t.next_derived)
	{
		if (t.kind == kind && t.len == len && mem::equals(t.args, args) && t.variadic == variadic) return t;
	}
	Type* type = self.make(kind, inner);
	type.len = len.copy(&self.arena);
	type.args = alloc::clone_slice(&self.arena, args);
	type.variadic = variadic;
	if (kind == TYPE_NAMED)
	{
		type.name = inner.name;
		type.qname = inner.qname;
	}
	type.next_derived = inner.derived;
	inner.derived = type;
	return type;
}

<*
 The generic type an instance is made from; any other type itself.
*>
fn Type* Type.generic_base(&self) => self.kind == TYPE_NAMED && self.args.len ? self.inner : self;

<*
 The type `self` is built on, through pointers, optionals, slices, arrays and vectors: `List{int}` for
 `List{int}[]*`.
*>
fn Type* Type.root(&self)
{
	Type* t = self;
	while (t.kind != TYPE_NAMED && t.kind != TYPE_FUNCTION && t.inner) t = t.inner;
	return t;
}

<*
 The type holding a nested struct or union, or null.
*>
fn Type* Type.outer(&self) => self.kind == TYPE_NAMED && !self.args.len ? self.inner : null;

fn sz? Type.to_format(&self, Formatter* f) @dynamic
{
	switch (self.kind)
	{
		case TYPE_NAMED:
			sz n;
			if (Type* outer = self.outer()) n += f.printf("%s.", outer)!;
			n += f.print(self.name)!;
			if (!self.args.len) return n;
			n += f.print("{")!;
			foreach (i, arg : self.args) n += f.printf(i ? ", %s" : "%s", arg)!;
			return n + f.print("}")!;
		case TYPE_POINTER: return f.printf("%s*", self.inner);
		case TYPE_SLICE: return f.printf("%s[]", self.inner);
		case TYPE_ARRAY: return f.printf("%s[%s]", self.inner, self.len);
		case TYPE_VECTOR: return f.printf("%s[<%s>]", self.inner, self.len);
		case TYPE_OPTIONAL: return f.printf("%s?", self.inner);
		case TYPE_FUNCTION:
			sz n = f.printf("fn %s(", self.inner)!;
			foreach (i, param : self.args) n += f.printf(i ? ", %s" : "%s", param)!;
			if (self.variadic) n += f.print(self.args.len ? ", ..." : "...")!;
			return n + f.print(")")!;
		default:
			return f.print(self.name);
	}
}
