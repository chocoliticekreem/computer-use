import argparse
import json


def main() -> None:
    p = argparse.ArgumentParser(prog="tomer", description="Tomer: your agent on your real phone")
    sub = p.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="Run one task on the phone from the terminal")
    r.add_argument("task")
    r.add_argument("--driver", default="mirror", help="mirror | phoned | dry:<image.png>")
    r.add_argument("--steps", type=int, default=40)
    s = sub.add_parser("serve", help="Start the Tomer web UI")
    s.add_argument("--driver", default="mirror")
    s.add_argument("--port", type=int, default=8787)
    args = p.parse_args()

    if args.cmd == "serve":
        import uvicorn

        from tomer.server import build_app

        uvicorn.run(build_app(args.driver), host="127.0.0.1", port=args.port)
        return

    from tomer.agent import Run

    driver = _driver(args.driver)

    def emit(kind: str, data: dict) -> None:
        if kind != "screen":
            print(kind, json.dumps(data)[:300])

    def approve(summary: str) -> bool:
        return input(f"\nAPPROVE? {summary}\n[y/N] ").strip().lower() == "y"

    print(Run(args.task, driver, emit, approve, max_steps=args.steps).run())
    if hasattr(driver, "log"):
        print("actions:", driver.log)


def _driver(spec: str):
    if spec.startswith("dry:"):
        from tomer.drivers.dry import DryDriver

        return DryDriver(spec[4:])
    from tomer.drivers import make_driver

    return make_driver(spec)
