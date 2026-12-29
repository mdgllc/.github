<?php

// PHP's built-in server with the same paths as docs/nginx/bedrock.conf (boot-check.sh)
$web = dirname(__DIR__, 2) . '/web';
$uri = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?: '/';
$path = $uri;
if (preg_match('#^/((wp-admin|wp-includes)(/.*)?|wp-[a-z0-9-]+\.php|xmlrpc\.php)$#', $uri)) {
    $path = '/wp' . $uri;
}
$file = $web . $path;
if (is_dir($file)) {
    $file = rtrim($file, '/') . '/index.php';
}
if (!is_file($file) || !str_ends_with($file, '.php')) {
    $file = $web . '/index.php';
}
$_SERVER['HTTPS'] = 'on';
$_SERVER['SCRIPT_FILENAME'] = $file;
$_SERVER['SCRIPT_NAME'] = $_SERVER['PHP_SELF'] = $uri;
chdir(dirname($file));
require $file;
