<?php

$finder = PhpCsFixer\Finder::create()
    ->in([
        __DIR__ . '/config',
        __DIR__ . '/web/app/mu-plugins',
        __DIR__ . '/web/app/themes/example',
    ])
    ->append([
        __DIR__ . '/web/index.php',
        __DIR__ . '/web/wp-config.php',
    ])
    ->exclude(['bedrock-disallow-indexing']);

return (new PhpCsFixer\Config())
    ->setFinder($finder)
    ->setRules([
        '@PSR12' => true,
        'array_syntax' => ['syntax' => 'short'],
        'full_opening_tag' => true,
        'no_unused_imports' => true,
        'trailing_comma_in_multiline' => true,
        'whitespace_after_comma_in_array' => true,
    ]);
