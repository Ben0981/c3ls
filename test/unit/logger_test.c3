module lsp::logger_test @test;
import lsp, std::io;

fn void init_opens_the_log_file()
{
	Path log_path = path::temp_directory(tmem)!!.tappend("c3ls_logger_test.log")!!;
	String saved_path = server::log_path;
	server::log_path = (String)log_path;
	defer server::log_path = saved_path;
	defer (void)file::delete((String)log_path);

	logger::init();
	assert(logger::has_log_file);
	(void)io::fprintfn(&logger::log_file, "written through the log file");
	logger::close();

	String text = (String)file::load(tmem, (String)log_path)!!;
	assert(text.contains("written through the log file"), "log file: %s", text);
}
