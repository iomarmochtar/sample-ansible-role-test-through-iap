#!/usr/bin/env python

import sys
import socket
import subprocess
import logging
from time import sleep
from argparse import ArgumentParser
from contextlib import contextmanager
from typing import Optional, List, Iterator 
from random import randrange
from socket import socket, error as socket_err

logging.basicConfig(
    level=logging.INFO,
    format="{asctime} - {levelname} - {message}",
    style="{",
    datefmt="%Y-%m-%d %H:%M:%S",
)

def is_listen(port: int, host: str="127.0.0.1") -> bool:
    s = socket()
    try:
        socket().connect((host, port))
    except socket_err as e:
        return False

    finally:
        s.close()
        
    return True

def random_local_port(start: Optional[int] = 1024, end: Optional[int] = 49151) -> int:
    """
    get randomized port (TCP) that still available in local
    """
    while True:
        local_port = randrange(start, end)
        if not is_listen(port=local_port):
            return local_port

@contextmanager
def iap_ssh_port_forward(
    instance: str,
    project: str,
    zone: str,
    instance_port: int = 22,
    local_port: Optional[int] = None
) -> Iterator[Optional[int]]:
    """
    run gcloud IAP tunnel in bridging to GCE instance.
    if the port is accessible, then will return the local forwarded port
    """
    if not local_port:
        local_port = random_local_port()

    gcloud_iap_tunnel_cmd = (
        "gcloud compute start-iap-tunnel "
        f"{instance} {instance_port} --local-host-port=127.0.0.1:{local_port} "
        f"--zone={zone} --project={project} --verbosity=info --quiet"
    )
    logging.info(f"run cmd: {gcloud_iap_tunnel_cmd}")

    process = subprocess.Popen(
        gcloud_iap_tunnel_cmd.split(),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    listen_msg = "Testing if tunnel connection works"
    while True:
        output_stderr = process.stderr.readline()
        # process already finish
        if not output_stderr and process.poll() is not None:  # Process has finished
            break

        output_stderr = output_stderr.strip()
        logging.debug(f"[GCLOUD OUTPUT:STDERR] {output_stderr}")
        if output_stderr and listen_msg in output_stderr:
            sleep(2)
            logging.info(f"forwarded to port 127.0.0.1:{local_port}")
            try:
                yield local_port 
            finally:
                process.terminate()
                process.wait()
            return
    yield None


def main(args: List[str]=[]) -> None:
    argparse = ArgumentParser(description="wait for listening port in GCE instance is open through IAP tunneling")
    argparse.add_argument("-d", "--debug", action="store_true", default=False)
    argparse.add_argument("--instance", required=True, help="GCE instance name")
    argparse.add_argument("--project", required=True, help="project where GCE instance located")
    argparse.add_argument("--zone", required=True, help="zone of the GCE instance")
    argparse.add_argument("--instance-port", type=int, default=22, help="instance port that will be forwarded")
    argparse.add_argument("--local-port", type=int, help="the port that will be listen, default to randomized")
    argparse.add_argument("-s", "--interval-second", type=int, default=3, help="delay between forwarding attempt")
    argparse.add_argument("-m", "--max-attempt", type=int, default=10, help="max attempt untill the port can be forwarded/listen on local")

    parsed = argparse.parse_args(args)
    if parsed.debug:
        logging.getLogger().setLevel(logging.DEBUG)

    attempt = parsed.max_attempt
    while attempt != 0:
        with iap_ssh_port_forward(instance=parsed.instance,
                                project=parsed.project,
                                zone=parsed.zone,
                                local_port=parsed.local_port or None,
                                instance_port=parsed.instance_port or None) as local_listen:
            logging.debug(f"forwarded on {local_listen}, check if it's can be accessed")
            if is_listen(port=local_listen):
                logging.info(f"port {parsed.instance_port} is listen on instance `{parsed.instance}`")
                return

            logging.warning(f"port {parsed.instance_port} cannot be reach for instance `{parsed.instance}` [attempt remain: {attempt}]")

        sleep(parsed.interval_second)
        attempt -= 1

    logging.error(f"port {parsed.instance_port} is not listen on `{parsed.instance}`")
    sys.exit(1)

if __name__ == "__main__":
    main(args=sys.argv[1:])
