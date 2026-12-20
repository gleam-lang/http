-module(gleam_http_ffi).
-export([split_binary_once/2, split_before/3]).

split_binary_once(Data, Pattern) ->
    case binary:split(Data, Pattern) of
        [Before, After] -> {split, Before, After};
        [_] -> no_match
    end.

split_before(Data, Pattern, Start) ->
    Scope = {Start, byte_size(Data) - Start},
    case binary:match(Data, Pattern, [{scope, Scope}]) of
        {Index, _} ->
            <<Before:Index/binary, After/bits>> = Data,
            {split, Before, After};
        nomatch -> no_match
    end.
