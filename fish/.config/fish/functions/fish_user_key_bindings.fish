function fish_user_key_bindings
    bind \t _fzy_tab_complete

    # autopair
    bind '(' '__fish_autopair open_paren'
    bind ')' '__fish_autopair close_paren'
    bind '{' '__fish_autopair open_brace'
    bind '}' '__fish_autopair close_brace'
    bind '[' '__fish_autopair open_bracket'
    bind ']' '__fish_autopair close_bracket'
    bind '<' '__fish_autopair open_angle'
    bind '>' '__fish_autopair close_angle'
    bind '"' '__fish_autopair dquote'
    bind "'" '__fish_autopair squote'
end
