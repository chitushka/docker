<?php
// Один список применяется при сборке, в CLI и при проверке FPM.
$required = explode(' ', 'apcu bcmath calendar Core ctype curl date dba dom exif FFI fileinfo filter ftp gd gettext gmp hash iconv igbinary intl json ldap libxml mbstring mysqli mysqlnd oci8 odbc openssl pcntl pcre PDO PDO_Firebird pdo_mysql PDO_ODBC pdo_pgsql pdo_sqlite pdo_sqlsrv pgsql Phar posix readline redis Reflection session shmop SimpleXML smbclient soap sockets sodium SPL sqlite3 sqlsrv standard sysvmsg sysvsem sysvshm tokenizer xml xmlreader xmlrpc xmlwriter xsl Zend_OPcache zip zlib mqseries artemis leptonica xdebug');
$required = array_map(fn($name) => str_replace('Zend_OPcache', 'Zend OPcache', $name), $required);
$loaded = array_map('strtolower', get_loaded_extensions());
$missing = array_filter($required, fn($name) => !in_array(strtolower($name), $loaded, true));
if (PHP_MAJOR_VERSION !== 8 || PHP_MINOR_VERSION !== 5 || $missing) {
    throw new RuntimeException('Unexpected PHP version or missing modules: '.implode(', ', $missing));
}
$check = function ($ok, $label) { if (!$ok) throw new RuntimeException($label); };
$check(in_array('Xdebug', get_loaded_extensions(true), true) && function_exists('xdebug_info'), 'Xdebug Zend extension');
$check(count(array_intersect(['firebird', 'mysql', 'odbc', 'pgsql', 'sqlite', 'sqlsrv'], PDO::getAvailableDrivers())) === 6, 'PDO drivers');
$check((new PDO('sqlite::memory:'))->query('SELECT 42')->fetchColumn() == 42, 'SQLite');
$check(igbinary_unserialize(igbinary_serialize(['test' => 42])) === ['test' => 42], 'igbinary');
$check(defined('Redis::SERIALIZER_IGBINARY'), 'Redis igbinary support');
$check(apcu_store('php85-smoke', 42) && apcu_fetch('php85-smoke') === 42, 'APCu');
apcu_delete('php85-smoke');
$check(FFI::cdef('int abs(int);')->abs(-42) === 42, 'FFI');
$image = imagecreatetruecolor(2, 2);
ob_start(); imagepng($image); $png = ob_get_clean();
$check(str_starts_with($png, "\x89PNG"), 'GD');
$check(class_exists('Leptonica\\Image') && preg_match('/^\d+\.\d+/', leptonica_version()), 'Leptonica');
$decoded = Leptonica\Image::fromString($png);
$check($decoded->getWidth() === 2 && $decoded->getHeight() === 2, 'GD / Leptonica PNG');
$payload = ['test' => 42];
$check(xmlrpc_decode(xmlrpc_encode($payload)) === $payload, 'XML-RPC');
$check(oci_client_version() !== '' && function_exists('mqseries_strerror'), 'Vendor clients');
echo json_encode(['status' => 'ok', 'php' => PHP_VERSION, 'sapi' => PHP_SAPI, 'extensions' => $required, 'xdebug_version' => phpversion('xdebug')], JSON_UNESCAPED_SLASHES), "\n";
