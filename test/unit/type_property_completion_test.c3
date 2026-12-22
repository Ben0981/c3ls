module lsp::type_property_completion_test @test;
import analyzer, lsp, uri, std::sort, std::collections::list;

const String HEAD = "module t::gen <Type>;\nstruct Box { Type v; }\nfn usz box_size(Box b) => Type::size;\nmodule t;\nimport t::gen;\nstruct Point @tag(\"k\", 1) { int x; }\nstruct Sub { inline Point p; int y; }\nunion Un { int a; float b; }\nenum Color : (int val) { RED { 3 }, GREEN { 42 } }\nenum Plain { ONE, TWO }\nbitstruct Flags : uint { bool a : 0; }\ntypedef MyInt = int;\ntypedef MyInt2 = MyInt;\ntypedef MyFloat = float;\ntypedef MySlice = int[];\ntypedef MyPoint = Point;\ntypedef MyArr = int[4];\ntypedef MyColor = Color;\nalias IntAlias = int;\nalias PointAlias = Point;\nalias SliceAlias = int[];\nalias Cb = fn int(int x);\nconstset Lone : int { A = 1, B = 2 }\ninterface Shape { fn int area(); }\nfn int some_fn(int x) => x;\n";

struct BaseProps
{
	String base;
	String labels;
}

macro String labels_at(String src)
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/props.c3", src);
	String before = src[:src.rindex_of("::")!! + 2];
	sz line = before.count("\n");
	sz col = before.len - (before.rindex_of_char('\n') ?? -1) - 1;
	List{String} labels;
	labels.tinit();
	foreach (item : completion::resolve(&proj, uri::from_file_path(tmem, "/virtual/props.c3"), { line, col }, { .triggerKind = INVOKED })!!)
	{
		if (!labels.contains(item.label)) labels.push(item.label);
	}
	sort::quicksort(labels.array_view());
	return string::tjoin(labels.array_view(), " ");
}

fn void each_type_offers_its_properties()
{
	BaseProps[*] cases = {
		{ "int", "alignment has_equals is_ordered kind max methods min name qname size typeid" },
		{ "char", "alignment has_equals is_ordered kind max methods min name qname size typeid" },
		{ "bool", "alignment has_equals is_ordered kind methods name qname size typeid" },
		{ "double", "alignment has_equals inf is_ordered kind max methods min name nan qname size typeid" },
		{ "any", "alignment has_equals is_ordered kind methods name qname size typeid" },
		{ "typeid", "alignment has_equals is_ordered kind methods name qname size typeid" },
		{ "fault", "alignment has_equals is_ordered kind methods name qname size typeid" },
		{ "untypedlist", "cname has_equals is_ordered kind methods name qname typeid" },
		{ "void", "alignment has_equals is_ordered kind name qname size typeid" },
		{ "int[]", "alignment cname has_equals inner is_ordered kind methods name qname size typeid" },
		{ "int[4]", "alignment cname has_equals inner is_ordered kind len methods name qname size typeid" },
		{ "int[<2>]", "alignment cname has_equals inner is_ordered kind len methods name qname size typeid" },
		{ "int*", "alignment cname has_equals inner is_ordered kind methods name qname size typeid" },
		{ "Point[]", "alignment cname has_equals inner is_ordered kind methods name qname size typeid" },
		{ "Point*", "alignment cname has_equals inner is_ordered kind methods name qname size typeid" },
		{ "Point", "alignment cname get_tag has_equals has_tag is_anonymous is_nested is_ordered is_substruct kind members methods name parent qname size tags typeid" },
		{ "Sub", "alignment cname get_tag has_equals has_tag is_anonymous is_nested is_ordered is_substruct kind members methods name parent qname size tags typeid" },
		{ "Un", "alignment cname get_tag has_equals has_tag is_anonymous is_nested is_ordered kind members methods name qname size tags typeid" },
		{ "Color", "alignment cname from_ordinal get_tag has_equals has_tag inner is_ordered kind len lookup_field members methods name names qname size tags typeid values" },
		{ "Plain", "alignment cname from_ordinal get_tag has_equals has_tag inner is_ordered kind len members methods name names qname size tags typeid values" },
		{ "Flags", "alignment cname get_tag has_equals has_tag inner is_anonymous is_nested is_ordered kind members methods name parent qname size tags typeid" },
		{ "Lone", "alignment cname from_ordinal get_tag has_equals has_tag inner is_ordered kind len max methods min name names parent qname size tags typeid values" },
		{ "Shape", "alignment has_equals is_ordered kind methods name qname size typeid" },
		{ "Cb", "alignment has_equals is_ordered kind methods name param_struct params qname returns size typeid" },
		{ "MyInt", "alignment cname get_tag has_equals has_tag inner is_ordered kind max methods min name parent qname size tags typeid" },
		{ "MyInt2", "alignment cname get_tag has_equals has_tag inner is_ordered kind max methods min name parent qname size tags typeid" },
		{ "MyFloat", "alignment cname get_tag has_equals has_tag inf inner is_ordered kind max methods min name nan parent qname size tags typeid" },
		{ "MySlice", "alignment cname get_tag has_equals has_tag inner is_ordered kind methods name parent qname size tags typeid" },
		{ "MyPoint", "alignment cname get_tag has_equals has_tag inner is_ordered is_substruct kind members methods name parent qname size tags typeid" },
		{ "MyArr", "alignment cname get_tag has_equals has_tag inner is_ordered kind len methods name parent qname size tags typeid" },
		{ "MyColor", "alignment cname get_tag has_equals has_tag inner is_ordered kind len members methods name names parent qname size tags typeid values" },
		{ "IntAlias", "alignment has_equals is_ordered kind max methods min name qname size typeid" },
		{ "PointAlias", "alignment cname get_tag has_equals has_tag is_anonymous is_nested is_ordered is_substruct kind members methods name parent qname size tags typeid" },
		{ "SliceAlias", "alignment cname has_equals inner is_ordered kind methods name qname size typeid" },
		{ "Box{int}", "alignment cname generic_args generic_qname get_tag has_equals has_tag is_anonymous is_generic is_nested is_ordered is_substruct kind members methods name parent qname size tags typeid" },
		{ "$Typeof(a)", "alignment has_equals is_ordered kind max methods min name qname size typeid" },
		{ "$Typeof(some_fn)", "alignment has_equals is_ordered kind methods name param_struct params qname returns size typeid" },
		{ "$Typeof(&some_fn)", "alignment has_equals is_ordered kind methods name param_struct params qname returns size typeid" },
		{ "String", "alignment cname get_tag has_equals has_tag inner is_ordered kind methods name parent qname size tags typeid" },
	};
	foreach (c : cases)
	{
		String src = string::tformat("%sfn void probe(int a)\n{\n\tvar v @safeinfer = %s::\n}\n", HEAD, c.base);
		String got = labels_at(src);
		assert(got == c.labels, "%s:: offers `%s`, not `%s`", c.base, got, c.labels);
	}
}

fn void generic_parameter_offers_every_property()
{
	List{String} names;
	names.tinit();
	foreach (prop : TypeProperty::values) names.push(prop.name);
	sort::quicksort(names.array_view());
	String all = string::tjoin(names.array_view(), " ");
	test::eq(labels_at("module t::gen <Type>;\nstruct Box { Type v; }\nfn usz box_size(Box b) => Type::\n"), all);
}

fn void module_path_offers_its_members()
{
	assert(labels_at("module t::util;\nfn void say() {}\nmodule t;\nimport t::util;\nfn void f()\n{\n\tutil::\n}\n").contains("say"));
}
