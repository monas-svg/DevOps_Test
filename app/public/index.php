<?php

declare(strict_types=1);

require __DIR__ . '/../vendor/autoload.php';

use App\Database;
use App\Router;

$router = new Router(
    static fn (): Database => Database::fromEnv(),
    getenv('APP_ENV') ?: 'dev',
    // Cloud Run injects K_REVISION, handy to see which revision answered.
    getenv('K_REVISION') ?: 'local',
);

[$status, $type, $body] = $router->dispatch($_SERVER['REQUEST_METHOD'] ?? 'GET', $_SERVER['REQUEST_URI'] ?? '/');

http_response_code($status);
header('Content-Type: ' . $type);
header('X-Content-Type-Options: nosniff');
echo $body;
