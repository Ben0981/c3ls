module lsp::formatter_table_scaling_test;
import lsp, std::time;

<*
 A constant byte table of `count` elements, 16 per line.
*>
fn String table_source(int count)
{
	DString out = dstring::temp();
	out.appendf("module app;\nconst char[%d] TABLE = {\n", count);
	for (int row = 0; row < count / 16; row++)
	{
		out.append("    ");
		for (int col = 0; col < 16; col++) out.appendf("0x%02x, ", (row * 16 + col) & 0xff);
		out.append("\n");
	}
	out.append("};\n");
	return out.str_view();
}

<* Best of three timings of formatting `src`. *>
fn NanoDuration time_formatting(String src)
{
	NanoDuration best = (NanoDuration)long::max;
	for (int run = 0; run < 3; run++)
	{
		Clock start = clock::now();
		(void)formatting::format_source(tmem, src, formatting::DEFAULT_CONFIG);
		NanoDuration elapsed = start.mark();
		if (elapsed < best) best = elapsed;
	}
	return best;
}

fn void table_formatting_time_grows_linearly() @test
{
	NanoDuration small = time_formatting(table_source(8192));
	NanoDuration large = time_formatting(table_source(32768));
	// 4x the input: linear work gives a ratio near 4, quadratic near 16.
	double ratio = (double)large / (double)small;
	assert(ratio < 8.0, "4x input took %.1fx time (%s -> %s)", ratio, small, large);
}
