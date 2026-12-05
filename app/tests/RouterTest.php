<?php

declare(strict_types=1);

namespace App\Tests;

use App\Database;
use App\Router;
use PHPUnit\Framework\TestCase;
use RuntimeException;

final class RouterTest extends TestCase
{
    private function router(?callable $db = null): Router
    {
        return new Router($db ?? static fn () => throw new RuntimeException('no db in this test'), 'test', 'rev-1');
    }

    public function testHomeRendersEnvironmentAndRevision(): void
    {
        [$status, $type, $body] = $this->router()->dispatch('GET', '/');

        $this->assertSame(200, $status);
        $this->assertStringContainsString('text/html', $type);
        $this->assertStringContainsString('rev-1', $body);
        $this->assertStringContainsString('/static/style.css', $body);
    }

    public function testHealthzNeverTouchesTheDatabase(): void
    {
        // the factory throws if it is called, so passing proves /healthz never touches the db
        [$status, , $body] = $this->router()->dispatch('GET', '/healthz');

        $this->assertSame(200, $status);
        $this->assertSame('ok', $body);
    }

    public function testTrailingSlashAndQueryStringAreIgnored(): void
    {
        [$status] = $this->router()->dispatch('GET', '/healthz/?probe=1');

        $this->assertSame(200, $status);
    }

    public function testUnknownRouteIs404(): void
    {
        [$status] = $this->router()->dispatch('GET', '/nope');

        $this->assertSame(404, $status);
    }

    public function testPostIsRejected(): void
    {
        [$status] = $this->router()->dispatch('POST', '/');

        $this->assertSame(405, $status);
    }

    public function testDbEndpointReturns503WhenDatabaseIsDown(): void
    {
        [$status, , $body] = $this->router()->dispatch('GET', '/db');

        $this->assertSame(503, $status);
        $this->assertStringNotContainsString('no db in this test', $body, 'internal error must not leak');
    }

    public function testDbEndpointReturnsServerInfoWhenUp(): void
    {
        $pdo = new \PDO('sqlite::memory:');
        // sqlite has no VERSION() or NOW(), so register small stand-ins and ping() runs as is
        $pdo->sqliteCreateFunction('VERSION', static fn () => '8.0-test');
        $pdo->sqliteCreateFunction('NOW', static fn () => '2026-01-01 00:00:00');
        $pdo->setAttribute(\PDO::ATTR_DEFAULT_FETCH_MODE, \PDO::FETCH_ASSOC);

        [$status, , $body] = $this->router(static fn () => new Database($pdo))->dispatch('GET', '/db');

        $this->assertSame(200, $status);
        $this->assertSame('8.0-test', json_decode($body, true)['version']);
    }
}
