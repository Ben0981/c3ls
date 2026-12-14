module lsp::reflection_completion_test @test;
import lsp, uri, std::sort, std::collections::list;

const String HEAD = "module t;\nstruct Point { int x; }\nbitstruct Flags : uint { bool a : 0; }\nenum Color { RED, GREEN }\nconst int CONST_VAL = 3;\nint global_var = 4;\nfn int some_fn(int x) => x;\nmacro some_macro(x) => x;\nfn int Point.get_x(&self) => self.x;\ninterface Shape { fn int area(); }\nalias Cb = fn int(int x);\nfaultdef SOME_FAULT;\n";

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
	uint line = (uint)before.count("\n");
	uint col = (uint)(before.len - (before.rindex_of_char('\n') ?? -1) - 1);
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
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(a)", "alignment get_tag has_equals has_tag is_ordered name qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(prm)", "alignment get_tag has_equals has_tag is_ordered name qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(cb)", "alignment get_tag has_equals has_tag is_ordered name qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(global_var)", "alignment cname get_tag has_equals has_tag is_ordered name qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(CONST_VAL)", "alignment cname get_tag has_equals has_tag is_ordered name qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(p.x)", "alignment has_equals is_ordered offset size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(fl.a)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Point.x)", "alignment get_tag has_equals has_tag is_ordered members name offset size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Flags.a)", "alignment bitoffset bitsize get_tag has_equals has_tag is_ordered members name size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(some_fn)", "cname get_tag has_equals has_tag is_ordered name param_struct qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Point.get_x)", "cname get_tag has_equals has_tag is_ordered name param_struct qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Shape.area)", "cname get_tag has_equals has_tag is_ordered name param_struct qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(p.get_x)", "has_equals is_ordered offset size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(some_macro)", "get_tag has_tag name qname type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Color.RED)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(SOME_FAULT)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(1)", "alignment has_equals is_ordered size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "$reflect(Point)", "" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$reflect($c)", "alignment has_equals is_ordered size type" },
		{ "macro @expr_probe(#x)\n{\n\tvar $v = %s.\n}\n", "$reflect(#x)", "alignment bitoffset bitsize cname get_tag has_equals has_tag is_ordered members name offset param_struct qname size type" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "t", "inner kind len names parent size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$t", "alignment cname get_tag has_equals has_tag is_ordered is_substruct kind members methods name parent qname size" },
		{ "fn void probe(int prm)\n{\n\tint a;\n\tPoint p;\n\tFlags fl;\n\tCb cb;\n\ttypeid t = int::typeid;\n\tvar v @safeinfer = %s.\n}\n", "Point::typeid", "alignment cname get_tag has_equals has_tag is_ordered is_substruct kind members methods name parent qname size" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$u", "alignment cname from_ordinal generic_args generic_qname get_tag has_equals has_tag inf inner is_generic is_ordered is_substruct kind len lookup_field max members methods min name names nan param_struct params parent qname returns size values" },
		{ "macro ct_probe(typeid $u)\n{\n\tvar $c = 3;\n\tvar $t = Point::typeid;\n\tvar $w = $Typeof(1)::typeid;\n\tvar $v = %s.\n}\n", "$w", "alignment cname from_ordinal generic_args generic_qname get_tag has_equals has_tag inf inner is_generic is_ordered is_substruct kind len lookup_field max members methods min name names nan param_struct params parent qname returns size values" },
	};
	foreach (c : cases)
	{
		String got = labels_after_dot(string::tformat("%s%s", HEAD, string::tformat(c.body, c.base)));
		assert(got == c.labels, "%s. offers `%s`, not `%s`", c.base, got, c.labels);
	}
}
