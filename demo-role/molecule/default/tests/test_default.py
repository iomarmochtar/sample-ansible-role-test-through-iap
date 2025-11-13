import pytest

@pytest.mark.parametrize("package", [
    "python3",
    "python3-venv"
])
def test_packages(host, package):
    assert host.package(package).is_installed