module lsp::utils;

import std::collections::list;
import analyzer::core, analyzer::core::constants, analyzer::lexer;

<*
 Byte offset in `content` of the LSP position `target_line`:`target_char`,
 whose character counts UTF-16 code units. A character past the end of its
 line is the line's end.
*>
fn sz compute_byte_offset(String content, sz target_line, sz target_char)
{
	sz offset = 0;
	for (sz line = 0; line < target_line && offset < content.len; line++)
	{
		offset += (content[offset..].index_of_char('\n') ?? (content.len - offset)) + 1;
	}
	sz units = 0;
	while (offset < content.len && units < target_char && content[offset] != '\n')
	{
		sz bytes = content.len - offset;
		if (try codepoint = conv::utf8_to_char32(&content[offset], &bytes))
		{
			units += codepoint > 0xFFFF ? 2 : 1;
		}
		else
		{
			// An invalid byte counts as one unit.
			bytes = 1;
			units++;
		}
		offset += bytes;
	}
	return min(offset, content.len);
}

<*
 Extracts a token prefix preceding a byte offset.
*>
fn String extract_prefix(String text, sz byte_offset)
{
	if (byte_offset == 0 || byte_offset > text.len) return "";

	sz start_idx = byte_offset;
	while (start_idx > 0)
	{
		char character = text[start_idx - 1];
		if (lexer::is_ident(character))
		{
			start_idx--;
		}
		else
		{
			switch (character)
			{
				case '@':
				case '#':
					start_idx--;
				case '$':
					start_idx--;
					// `$$` prefixes compiler builtins.
					if (start_idx > 0 && text[start_idx - 1] == '$') start_idx--;
				default:
					break;
			}
			break;
		}
	}

	if (start_idx >= byte_offset) return "";
	return text[start_idx..byte_offset - 1];
}

<*
 Byte offset of `token` in `text`, the content it was lexed from.
*>
fn sz token_offset(String text, Token token) => token.value().ptr - text.ptr;

<*
 Number of tokens of `sf`, before its EOF, that start before `offset`.
 @param [&in] sf
*>
fn sz tokens_before(SourceFile* sf, sz offset)
{
	Token[] tokens = sf.lexer.tokens.array_view();
	sz count = 0;
	sz hi = tokens.len;
	while (count < hi)
	{
		sz mid = (count + hi) / 2;
		if (tokens[mid].kind != EOF && token_offset(sf.content, tokens[mid]) < offset)
		{
			count = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	return count;
}
