module lsp::io_handler;
import lsp::translator, std::io, std::net::os, std::os::win32, libc;

const O_BINARY = 0x8000;

fn void init()
{
	$if env::WIN32:
		win32::_setmode(libc::STDIN_FD, O_BINARY);
		win32::_setmode(libc::STDOUT_FD, O_BINARY);
	$endif
}

fn LspMessage? read_string(Allocator allocator, String message)
{
	ByteReader stream;
	return read(allocator, stream.init(message));
}

<*
  Reads a protocol-framed LSP message.
  @return "LSP message allocated with `allocator`"
  @return? translator::INVALID_MESSAGE, translator::INCOMPLETE_JSON, io::EOF
*>
fn LspMessage? read(Allocator allocator, InStream stream = &stdin_reader)
{
	// Headers come in any order, with case-insensitive names, and end at a blank line.
	sz content_length;
	bool in_headers;
	while (true)
	{
		String header = io::treadline(stream)!;
		if (!header)
		{
			if (in_headers) break;
			continue;
		}
		in_headers = true;
		if (try colon = header.index_of_char(':') && header[:colon].trim().compare_to_ignore_case("Content-Length") == 0)
		{
			content_length = string::to_integer{sz}(header[colon + 1..].trim()) ?? 0;
		}
	}
	if (content_length <= 0) return translator::INVALID_MESSAGE~;

	char[] body = mem::temp_array(char, content_length);
	if (catch io::read_all(stream, body)) return translator::INCOMPLETE_JSON~;

	LspMessage? message = translator::decode(allocator, (String)body);
	if (catch err = message)
	{
		log::error("LSP decode error caught: %s", err);
		return translator::INVALID_MESSAGE~;
	}
	return message;
}

<*
 Stdin read with the OS's own read call: unlike `io::stdin()`, whose libc
 `fread` waits until the whole requested length arrived, a read returns what
 the client has sent so far.
*>
struct RawStdin (InStream)
{
	bool at_end;
}

fn sz? RawStdin.read(&self, char[] bytes) @dynamic
{
	if (self.at_end) return 0;
	$if env::WIN32:
		Win32_DWORD got;
		if (!win32::readFile(win32::getStdHandle(win32::STD_INPUT_HANDLE), bytes.ptr, (Win32_DWORD)bytes.len, &got, null)) got = 0;
		sz count = got;
	$else
		sz count = max(libc::read(0, bytes.ptr, bytes.len), 0);
	$endif
	if (count == 0) self.at_end = true;
	return count;
}

fn char? RawStdin.read_byte(&self) @dynamic
{
	char[1] byte;
	return self.read(&byte)! == 1 ? byte[0] : io::EOF~;
}

RawStdin raw_stdin;
char[65536] stdin_buffer;
ReadBuffer stdin_reader;

<*
 Whether input is waiting: buffered in `stdin_reader`, or sent by the client and not read yet. Does not wait.
*>
fn bool has_pending()
{
	if (stdin_reader.array_view().len) return true;
	$if env::WIN32:
		Win32_DWORD available;
		return win32::peekNamedPipe(win32::getStdHandle(win32::STD_INPUT_HANDLE), null, 0, null, &available, null) && available > 0;
	$else
		Posix_pollfd pfd = { .fd = 0, .events = os::POLLIN };
		return os::poll(&pfd, 1, 0) > 0 && (pfd.revents & os::POLLIN);
	$endif
}

fn void write(String message) @inline
{
	io::print(message);
	io::stdout().flush()!!;
}
