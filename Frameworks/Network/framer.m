/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Framers: an application protocol the program writes, as the public
 * documentation of nw_framer describes it. The definition's start handler
 * is called when the protocol below is ready; it sets the framer's
 * handlers and says whether the framer is ready or will mark itself
 * ready. The input handler is called when bytes come from below: it parses
 * them (nw_framer_parse_input) and delivers messages up
 * (nw_framer_deliver_input, nw_framer_deliver_input_no_copy, which may
 * leave part of a message to be delivered as it arrives). The output
 * handler is called with each message the application sends: it writes
 * bytes down (nw_framer_write_output, nw_framer_write_output_no_copy
 * takes them from the message). The handlers run on the connection's
 * queue.
 */

#include "internal.h"

struct nw_framer_s {
	NW_HEADER;
	struct nw_layer *layer;		/* NULL once the connection ended */
	nw_framer_input_handler_t input;
	nw_framer_output_handler_t output;
	nw_framer_wakeup_handler_t wakeup;
	nw_framer_stop_handler_t stop;
	nw_framer_cleanup_handler_t cleanup;
	void *context;
	/* Input from below, not consumed. */
	uint8_t *in;
	size_t in_length, in_capacity;
	bool eof;
	/* A message being delivered as its bytes arrive. */
	size_t deliver_remaining;
	nw_content_context_t deliver_context;
	bool deliver_complete;
	/* The message the output handler is writing. */
	dispatch_data_t out;
	size_t out_offset;
	bool in_handler;
	bool cleaned;
};

NW_CLASS(nw_framer)

static void
nw_framer_cleanup(nw_framer_t framer)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->cleaned)
		return;
	f->cleaned = true;
	if (f->cleanup)
		f->cleanup(framer);
	nw_set_block((void **)&f->input, NULL);
	nw_set_block((void **)&f->output, NULL);
	nw_set_block((void **)&f->wakeup, NULL);
	nw_set_block((void **)&f->stop, NULL);
	nw_set_block((void **)&f->cleanup, NULL);
	/* The overlay's object may hold the framer: let it go now. */
	void *context = f->context;
	f->context = NULL;
	nw_release_opt(context);
}

static void
nw_framer_finalize(nw_framer_t framer)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	nw_framer_cleanup(framer);
	free(f->in);
	nw_release_opt(f->deliver_context);
	nw_release_opt(f->out);
}

static nw_protocol_definition_t
nw_framer_definition(nw_framer_t framer)
{
	return NW_FIELDS(nw_protocol_options, NW_FIELDS(nw_framer, framer)->layer->options)->definition;
}

void nw_framer_set_input_handler(nw_framer_t fr, nw_framer_input_handler_t h) { nw_set_block((void **)&NW_FIELDS(nw_framer, fr)->input, h); }
void nw_framer_set_output_handler(nw_framer_t fr, nw_framer_output_handler_t h) { nw_set_block((void **)&NW_FIELDS(nw_framer, fr)->output, h); }
void nw_framer_set_wakeup_handler(nw_framer_t fr, nw_framer_wakeup_handler_t h) { nw_set_block((void **)&NW_FIELDS(nw_framer, fr)->wakeup, h); }
void nw_framer_set_stop_handler(nw_framer_t fr, nw_framer_stop_handler_t h) { nw_set_block((void **)&NW_FIELDS(nw_framer, fr)->stop, h); }
void nw_framer_set_cleanup_handler(nw_framer_t fr, nw_framer_cleanup_handler_t h) { nw_set_block((void **)&NW_FIELDS(nw_framer, fr)->cleanup, h); }

void
nw_minkar_framer_set_context(nw_framer_t framer, void *object)
{
	nw_set(&NW_FIELDS(nw_framer, framer)->context, object);
}

void *
nw_minkar_framer_get_context(nw_framer_t framer)
{
	return NW_FIELDS(nw_framer, framer)->context;
}

bool
nw_minkar_framer_is_server(nw_framer_t framer)
{
	struct nw_layer *layer = NW_FIELDS(nw_framer, framer)->layer;
	return layer && NW_FIELDS(nw_connection, layer->connection)->inbound;
}

nw_framer_message_t
nw_framer_message_create(nw_framer_t framer)
{
	return nw_framer_protocol_create_message(nw_framer_definition(framer));
}

/* Runs block on the connection's queue: now, inside a handler; later otherwise. */
static void
nw_framer_on_queue(nw_framer_t framer, dispatch_block_t block)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->in_handler || f->layer == NULL) {
		if (f->layer)
			block();
		return;
	}
	nw_retain(framer);
	dispatch_block_t b = Block_copy(block);
	dispatch_async(nw_connection_queue(f->layer->connection), ^{
		if (NW_FIELDS(nw_framer, framer)->layer)
			b();
		Block_release(b);
		nw_release(framer);
	});
}

void
nw_framer_mark_ready(nw_framer_t framer)
{
	nw_framer_on_queue(framer, ^{
		nw_layer_ready(NW_FIELDS(nw_framer, framer)->layer);
	});
}

void
nw_framer_mark_failed_with_error(nw_framer_t framer, int error_code)
{
	nw_framer_on_queue(framer, ^{
		nw_error_t e = nw_error_create_posix(error_code ? error_code : EPROTO);
		nw_layer_fail(NW_FIELDS(nw_framer, framer)->layer, e);
		nw_release(e);
	});
}

bool
nw_framer_prepend_application_protocol(nw_framer_t framer, nw_protocol_options_t options)
{
	(void)framer; (void)options;
	NW_STUB("Network: nw_framer_prepend_application_protocol");
	return false;
}

/* --------------------------------------------------------------- input */

static nw_content_context_t
nw_framer_context_for(nw_framer_message_t message)
{
	nw_content_context_t context = nw_content_context_create("framer");
	if (message)
		nw_content_context_set_metadata_for_protocol(context, message);
	return context;
}

static void
nw_framer_up(nw_framer_t framer, const uint8_t *bytes, size_t length, nw_content_context_t context, bool complete)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	dispatch_data_t d = nw_data_create(bytes, length);
	nw_layer_input_up(f->layer, d, context, complete, false);
	nw_release(d);
}

static void
nw_framer_consume(struct nw_framer_s *f, size_t n)
{
	if (n > f->in_length)
		n = f->in_length;
	memmove(f->in, f->in + n, f->in_length - n);
	f->in_length -= n;
}

bool
nw_framer_parse_input(nw_framer_t framer, size_t minimum, size_t maximum, uint8_t *temp_buffer,
    nw_framer_parse_completion_t parse)
{
	(void)temp_buffer;
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->in_length == 0 && !f->eof)
		return false;
	if (f->in_length < minimum && !f->eof)
		return false;
	size_t n = f->in_length < maximum ? f->in_length : maximum;
	size_t used = parse(n ? f->in : NULL, n, f->eof && n == f->in_length);
	nw_framer_consume(f, used > n ? n : used);
	return true;
}

void
nw_framer_deliver_input(nw_framer_t framer, const uint8_t *buffer, size_t length, nw_framer_message_t message,
    bool is_complete)
{
	nw_content_context_t context = nw_framer_context_for(message);
	nw_framer_up(framer, buffer, length, context, is_complete);
	nw_release(context);
}

bool
nw_framer_deliver_input_no_copy(nw_framer_t framer, size_t length, nw_framer_message_t message, bool is_complete)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	nw_content_context_t context = nw_framer_context_for(message);
	if (f->in_length >= length) {
		nw_framer_up(framer, f->in, length, context, is_complete);
		nw_framer_consume(f, length);
		nw_release(context);
		return true;
	}
	/* What is here now, and the rest as it arrives. */
	size_t now = f->in_length;
	if (now)
		nw_framer_up(framer, f->in, now, context, false);
	nw_framer_consume(f, now);
	f->deliver_remaining = length - now;
	nw_set((void **)&f->deliver_context, context);
	f->deliver_complete = is_complete;
	nw_release(context);
	return false;
}

static void
nw_framer_run_input(nw_framer_t framer)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	for (int guard = 0; guard < 100000 && f->layer; guard++) {
		if (f->deliver_remaining) {
			size_t n = f->in_length < f->deliver_remaining ? f->in_length : f->deliver_remaining;
			if (n == 0)
				break;
			f->deliver_remaining -= n;
			bool last = f->deliver_remaining == 0;
			nw_framer_up(framer, f->in, n, f->deliver_context, last && f->deliver_complete);
			nw_framer_consume(f, n);
			if (!last)
				break;
			nw_set((void **)&f->deliver_context, NULL);
			continue;
		}
		if (f->input == NULL || (f->in_length == 0 && !f->eof))
			break;
		size_t before = f->in_length;
		f->in_handler = true;
		f->input(framer);
		f->in_handler = false;
		/* Again while the handler takes something and more is here. */
		if (f->in_length == before && f->deliver_remaining == 0)
			break;
	}
}

/* -------------------------------------------------------------- output */

bool
nw_framer_parse_output(nw_framer_t framer, size_t minimum, size_t maximum, uint8_t *temp_buffer,
    nw_framer_parse_completion_t parse)
{
	(void)temp_buffer;
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->out == NULL)
		return false;
	size_t size = dispatch_data_get_size(f->out) - f->out_offset;
	if (size < minimum)
		return false;
	size_t n = size < maximum ? size : maximum;
	dispatch_data_t sub = dispatch_data_create_subrange(f->out, f->out_offset, n);
	const void *bytes;
	size_t len;
	dispatch_data_t map = dispatch_data_create_map(sub, &bytes, &len);
	/* The block may change the bytes: a copy of its own. */
	uint8_t *copy = malloc(len ? len : 1);
	memcpy(copy, bytes, len);
	size_t used = parse(len ? copy : NULL, len, true);
	free(copy);
	dispatch_release(map);
	dispatch_release(sub);
	(void)used;
	return true;
}

void
nw_framer_write_output(nw_framer_t framer, const uint8_t *buffer, size_t length)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->layer == NULL)
		return;
	dispatch_data_t d = nw_data_create(buffer, length);
	nw_layer_output_down(f->layer, d, false);
	nw_release(d);
}

void
nw_framer_write_output_data(nw_framer_t framer, dispatch_data_t data)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->layer)
		nw_layer_output_down(f->layer, data, false);
}

bool
nw_framer_write_output_no_copy(nw_framer_t framer, size_t length)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->out == NULL || f->layer == NULL)
		return false;
	size_t size = dispatch_data_get_size(f->out) - f->out_offset;
	if (length > size)
		return false;
	if (length) {
		dispatch_data_t sub = dispatch_data_create_subrange(f->out, f->out_offset, length);
		nw_layer_output_down(f->layer, sub, false);
		nw_release(sub);
		f->out_offset += length;
	}
	return true;
}

void
nw_framer_schedule_wakeup(nw_framer_t framer, uint64_t milliseconds)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->layer == NULL || milliseconds == UINT64_MAX)
		return;
	nw_retain(framer);
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(milliseconds * NSEC_PER_MSEC)),
	    nw_connection_queue(f->layer->connection), ^{
		struct nw_framer_s *g = NW_FIELDS(nw_framer, framer);
		if (g->layer && g->wakeup) {
			g->in_handler = true;
			g->wakeup(framer);
			g->in_handler = false;
		}
		nw_release(framer);
	});
}

void
nw_framer_async(nw_framer_t framer, nw_framer_block_t block)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->layer == NULL)
		return;
	nw_retain(framer);
	nw_framer_block_t b = Block_copy(block);
	dispatch_async(nw_connection_queue(f->layer->connection), ^{
		struct nw_framer_s *g = NW_FIELDS(nw_framer, framer);
		if (g->layer) {
			bool was = g->in_handler;
			g->in_handler = true;
			b();
			g->in_handler = was;
			/* What the block wrote may let input go on. */
			nw_framer_run_input(framer);
		}
		Block_release(b);
		nw_release(framer);
	});
}

nw_endpoint_t
nw_framer_copy_remote_endpoint(nw_framer_t framer)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	return f->layer ? nw_connection_remote_endpoint(f->layer->connection) : NULL;
}

nw_endpoint_t
nw_framer_copy_local_endpoint(nw_framer_t framer)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	return f->layer ? nw_connection_local_endpoint(f->layer->connection) : NULL;
}

nw_protocol_options_t
nw_framer_copy_options(nw_framer_t framer)
{
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	return f->layer ? nw_retain(f->layer->options) : NULL;
}

/* --------------------------------------------------------------- layer */

static void
nw_framer_layer_start(struct nw_layer *layer)
{
	nw_framer_t framer = NW_ALLOC(nw_framer);
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	f->layer = layer;
	layer->state = framer;
	nw_framer_start_handler_t start = NW_FIELDS(nw_protocol_definition,
	    NW_FIELDS(nw_protocol_options, layer->options)->definition)->start_handler;
	nw_framer_start_result_t result = nw_framer_start_result_ready;
	if (start) {
		f->in_handler = true;
		result = start(framer);
		f->in_handler = false;
	}
	if (f->layer == NULL)
		return;
	if (result == nw_framer_start_result_ready)
		nw_layer_ready(layer);
	/* Input that came with the handshake. */
	nw_framer_run_input(framer);
}

static void
nw_framer_layer_input(struct nw_layer *layer, dispatch_data_t data, bool eof)
{
	nw_framer_t framer = layer->state;
	if (framer == NULL)
		return;
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	size_t size = dispatch_data_get_size(data);
	if (f->in_length + size > f->in_capacity) {
		f->in_capacity = (f->in_length + size) * 2 + 256;
		f->in = realloc(f->in, f->in_capacity);
	}
	dispatch_data_apply(data, ^bool(dispatch_data_t r, size_t o, const void *b, size_t l) {
		(void)r; (void)o;
		memcpy(f->in + f->in_length, b, l);
		f->in_length += l;
		return true;
	});
	if (eof)
		f->eof = true;
	nw_framer_run_input(framer);
	if (eof && f->layer) {
		nw_content_context_t final = nw_minkar_content_context_final_message();
		nw_layer_input_up(layer, NULL, final, true, true);
		nw_release(final);
	}
}

static void
nw_framer_layer_output(struct nw_layer *layer, dispatch_data_t data, nw_content_context_t context, bool is_complete)
{
	nw_framer_t framer = layer->state;
	if (framer == NULL)
		return;
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	nw_protocol_definition_t definition = NW_FIELDS(nw_protocol_options, layer->options)->definition;
	nw_framer_message_t message = context ? nw_content_context_copy_protocol_metadata(context, definition) : NULL;
	if (message == NULL)
		message = nw_framer_protocol_create_message(definition);
	if (f->output) {
		nw_set((void **)&f->out, data);
		f->out_offset = 0;
		f->in_handler = true;
		f->output(framer, message, dispatch_data_get_size(data), is_complete);
		f->in_handler = false;
		nw_set((void **)&f->out, NULL);
	}
	nw_release(message);
	if (f->layer && is_complete && (context == NULL || nw_content_context_get_is_final(context)))
		nw_layer_output_down(layer, NULL, true);
	if (f->layer)
		nw_framer_run_input(framer);
}

static void
nw_framer_layer_stop(struct nw_layer *layer)
{
	nw_framer_t framer = layer->state;
	if (framer == NULL)
		return;
	struct nw_framer_s *f = NW_FIELDS(nw_framer, framer);
	if (f->stop) {
		f->in_handler = true;
		(void)f->stop(framer);
		f->in_handler = false;
	}
	nw_framer_cleanup(framer);
	f->layer = NULL;
}

static void
nw_framer_layer_finalize(struct nw_layer *layer)
{
	nw_framer_t framer = layer->state;
	if (framer == NULL)
		return;
	NW_FIELDS(nw_framer, framer)->layer = NULL;
	layer->state = NULL;
	nw_release(framer);
}

const struct nw_layer_ops nw_framer_layer_ops = {
	.start = nw_framer_layer_start,
	.input = nw_framer_layer_input,
	.output = nw_framer_layer_output,
	.stop = nw_framer_layer_stop,
	.finalize = nw_framer_layer_finalize,
};
