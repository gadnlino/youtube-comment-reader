FROM public.ecr.aws/lambda/python:3.11

RUN yum update -y && yum install -y gcc gcc-c++ && yum clean all

COPY requirements.txt ${LAMBDA_TASK_ROOT}
RUN pip install --no-cache-dir -r requirements.txt

# Library source (built from monorepo context)
COPY comment_moment_matcher_src/ ${LAMBDA_TASK_ROOT}/comment_moment_matcher_src/
ENV PYTHONPATH="${LAMBDA_TASK_ROOT}/comment_moment_matcher_src:${PYTHONPATH}"

COPY handler.py ${LAMBDA_TASK_ROOT}

CMD ["handler.lambda_handler"]
