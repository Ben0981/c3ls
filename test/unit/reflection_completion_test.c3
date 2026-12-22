module lsp::reflection_completion_test @test;
import lsp, uri, std::sort, std::collections::list;

const String HEAD = "module t;\nstruct Point { int x; }\nbitstruct Flags : uint { bool a : 0; }\nenum Color { RED, GREEN }\nconst int CONST_VAL = 3;\nint global_var = 4;\nfn int some_fn(int x) => x;\nfn int[] slices(int[] xs) => xs;\nstruct Box <Type> { Type value; }\nmacro some_macro(x) => x;\nmacro int typed_macro(int x) => x;\nmacro @mixed(#expr, int a, $somevar) => 0;\nfn int Point.get_x(&self) => self.x;\ninterface Shape { fn int area(); }\nalias Cb = fn int(int x);\nfaultdef SOME_FAULT;\n";

struct DotCase
{
	String body;
	String base;
	String labels;
}

macro String labels_after_dot(String src)
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/reflect.c3", src);
	String before = src[:src.rindex_of_char('.')!! + 1];
	sz line = before.count("\n");
	sz col = before.len - (before.rindex_of_char('\n') ?? -1) - 1;
	List{String} labels;
	labels.tinit();
	foreach (item : completion::resolve(&proj, uri::from_file_path(tmem, "/virtual/reflect.c3"), { line, col }, { .triggerKind = INVOKED })!!)
	{
		if (!labels.contains(item.label)) labels.push(item.label);
	}
	sort::quicksort(labels.array_view());
	return string::tjoin(labels.array_view(), " ");
}

fn void reflected_values_offer_what_c3c_accepts()
{
	DotCase[*] cases = {
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(a)", "alignment get_tag has_equals has_tag is_ordered name qname size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(prm)", "alignment get_tag has_equals has_tag is_ordered name qname size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(cb)", "alignment get_tag has_equals has_tag is_ordered name qname size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(global_var)", "alignment cname get_tag has_equals has_tag is_ordered name qname size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(CONST_VAL)", "alignment cname get_tag has_equals has_tag is_ordered name qname size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(p.x)", "alignment has_equals is_ordered offset size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(fl.a)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Point.x)", "alignment get_tag has_equals has_tag is_anonymous is_nested is_ordered members name offset size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Flags.a)", "alignment bitoffset bitsize get_tag has_equals has_tag is_anonymous is_nested is_ordered members name size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(some_fn)", "cname get_tag has_equals has_tag is_ordered name param_struct params qname returns size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Point.get_x)", "cname get_tag has_equals has_tag is_ordered name param_struct params qname returns size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Shape.area)", "cname get_tag has_equals has_tag is_ordered name param_struct params qname returns size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(p.get_x)", "has_equals is_ordered offset size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(some_macro)", "get_tag has_tag name params qname tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(typed_macro)", "get_tag has_tag name params qname returns tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Color.RED)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(SOME_FAULT)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(1)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Point)", "" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect($c)", "alignment has_equals is_ordered size type" },
		{ "macro @expr_probe(#x)\n{\n\tvar $v = %s.\n}\n", "$reflect(#x)", "alignment bitoffset bitsize cname get_tag has_equals has_tag is_anonymous is_nested is_ordered members name offset param_struct params qname returns size tags type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "t", "inner kind len names parent size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$t", "alignment cname get_tag has_equals has_tag is_anonymous is_nested is_ordered is_substruct kind members methods name parent qname size tags" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "Point::typeid", "alignment cname get_tag has_equals has_tag is_anonymous is_nested is_ordered is_substruct kind members methods name parent qname size tags" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Point::members", "len" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Point::methods[0]", "len ptr" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Point::members[0]", "alignment get_tag has_equals has_tag is_anonymous is_nested is_ordered members name offset size tags type" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Flags::members[0]", "alignment bitoffset bitsize get_tag has_equals has_tag is_anonymous is_nested is_ordered members name size tags type" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Cb::params[0]", "alignment default_value get_tag has_equals has_tag is_ordered name size tags type" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(some_fn).params", "len" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(some_macro).params[0]", "default_value get_tag has_tag name tags" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(typed_macro).params[0]", "alignment default_value get_tag has_equals has_tag is_ordered name size tags type" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(@mixed).params[1]", "alignment default_value get_tag has_equals has_tag is_ordered name size tags type" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(@mixed).params[0]", "default_value get_tag has_tag name tags" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(some_fn).returns", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(typed_macro).returns", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(some_fn).params[0].type", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Cb::returns", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "int[]::inner", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar $v = %s.\n}\n", "$reflect(a).type", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(slices).params[0].type.inner", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect(slices).returns.inner", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Box{int}::generic_args[0]", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "Point::members[0].type", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_chain()\n{\n\tvar $r = $reflect(some_fn).returns;\n\tvar $v = %s.\n}\n", "$r", "alignment has_equals is_ordered kind max methods min name qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$u", "alignment cname from_ordinal generic_args generic_qname get_tag has_equals has_tag inf inner is_anonymous is_generic is_nested is_ordered is_substruct kind len lookup_field max members methods min name names nan param_struct params parent qname returns size tags values" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$w", "alignment has_equals is_ordered kind max methods min name qname size" },
	};
	foreach (c : cases)
	{
		String got = labels_after_dot(string::tformat("%s%s", HEAD, string::tformat(c.body, c.base)));
		assert(got == c.labels, "%s. offers `%s`, not `%s`", c.base, got, c.labels);
	}
}

fn void builtin_constants_include_pointer_and_vector_size()
{
	String partial = "module t;\nfn void probe()\n{\n\tint bits = $$;\n}\n";
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/constants.c3", partial);
	Uri u = uri::from_file_path(tmem, "/virtual/constants.c3");
	bool pointer_size;
	bool vector_size;
	foreach (item : completion::resolve(&proj, u, { 3, "\tint bits = $$".len }, { .triggerKind = INVOKED })!!)
	{
		if (item.label == "$$POINTER_SIZE") pointer_size = true;
		if (item.label == "$$VECTOR_SIZE") vector_size = true;
	}
	assert(pointer_size && vector_size, "missing: pointer %s, vector %s", pointer_size, vector_size);

	String used = "module t;\nfn void probe()\n{\n\tint bits = $$VECTOR_SIZE;\n}\n";
	proj.workspace.process_file("/virtual/constants.c3", used);
	String hover_text = hover::hover(&proj, u, { 3, "\tint bits = $$".len })!!;
	assert(hover_text.contains("SIMD vector registers"), "hover: %s", hover_text);
}
