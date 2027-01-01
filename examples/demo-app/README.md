# demo-app

Example of the golden path: this repository only holds code. The pipeline comes from
`ci/go-service.yml` and the deployment from `charts/service`, both in
[k3s-stack](https://github.com/DevDeNiro/k3s-stack).

```bash
go run .                      # http://localhost:8080
MESSAGE=bonjour go run .
```
