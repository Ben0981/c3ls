module lsp::analysis::signature_help;
import analyzer, lsp, uri, std::collections::list, std::io;

fn SignatureHelpResult? signature_help(LspProject* project, Uri uri, LspPosition pos)
{
	SourceFile* sf = project.workspace.get_source_file_by_path(uri.path)!;

	CallSite? site = query::call_site_at(sf, analysis::to_location(pos));
	if (catch site) return {.signatures = {} };
	sz active = site.argument;

	if (site.call.callee.kind == BUILTIN_EXPR)
	{
		Builtin? builtin = Builtin::lookup_field(name, site.call.callee.as(BuiltinExpr).name.text);
		if (catch builtin) return {.signatures = {} };
		List{ParameterInformation} params;
		params.tinit();
		foreach (param : builtin.params.tsplit(", ")) if (param.len) params.push({ .label = param });
		SignatureInformation[] sigs = alloc::alloc_array(tmem, SignatureInformation, 1);
		sigs[0] = {
			.label = builtin.signature(),
			.documentation = { .kind = MARKDOWN, .value = builtin.doc },
			.parameters = params.array_view(),
			.activeParameter = active
		};
		return { .signatures = sigs, .activeParameter = active };
	}

	AnalyzerContext* actx = project.workspace.ctx;
	CallTarget target = query::call_target(actx, sf, site.call);
	if (!target.decl) return {.signatures = {} };
	String symbol_name = target.name ? target.name.text : cursor::spelling(target.decl, tmem);

	GenericBinding binding = target.binding;
	String sig_label = query::bind_text(actx, declaration::signature(actx, target.decl, symbol_name, true), binding);
	// A function pointer is declared with an alias; its parameters are in the `fn` type behind it.
	if (target.decl.kind == VAR_DECL)
	{
		SourceFile* decl_sf = source_file::file_of(actx, target.decl) ?? sf;
		if (try fn_type = query::function_type(actx, decl_sf, target.decl.as(VarDecl).type.get() ?? null))
		{
			sig_label = string::tformat("%s: %s", sig_label, query::bind_text(actx, declaration::node_text(actx, fn_type), binding));
		}
	}

	List{ParameterInformation} params;
	params.tinit();
	foreach (param : target.params[target.first_param..])
	{
		if (!param || param.kind != VAR_DECL) continue;
		params.push({ .label = query::bind_text(actx, declaration::text(actx, param, true), binding) });
	}

	SignatureInformation[] sig_list = alloc::alloc_array(tmem, SignatureInformation, 1);
	sig_list[0] = {
		.label = sig_label,
		.documentation = {
			.kind = MARKDOWN,
			.value = declaration::docs(target.decl)
		},
		.parameters = params.array_view(),
		.activeParameter = active
	};

	return {
		.signatures = sig_list,
		.activeSignature = 0,
		.activeParameter = active
	};
}