-- Fix: stale 5-arg create_transfer overload makes 5-arg calls ambiguous.
drop function if exists public.create_transfer(text, text, text, bigint, uuid[]);
