/*
 * HTTP请求工具类
 * 基于 @ohos/axios 封装常用的网络请求功能
 */
import axios, {
  AxiosError,
  AxiosResponse,
  AxiosProgressEvent,
  InternalAxiosRequestConfig,
  AxiosRequestConfig,
  AxiosInstance,
  FormData
} from '@ohos/axios';
import { LOG } from '../common/Common';


const TAG = LOG.TAG;

// 请求响应接口
export interface HttpResponse<T = ESObject> {
  code: number;
  message: string;
  data: T;
  success: boolean;
}

// 请求配置接口
export interface HttpConfig extends AxiosRequestConfig {
  showLoading?: boolean;
  showError?: boolean;
}

// 上传进度回调类型
export type UploadProgressCallback = (progress: number) => void;

// 下载进度回调类型
export type DownloadProgressCallback = (progress: number) => void;

// 上传选项接口
export interface UploadOptions {
  filename?: string;
  type?: string;
  onProgress?: UploadProgressCallback;
  context?: Context;
}

// 下载选项接口
export interface DownloadOptions {
  onProgress?: DownloadProgressCallback;
  context?: Context;
}

// 自定义错误类
export class HttpError extends Error {
  public code?: number;
  public response?: AxiosResponse;

  constructor(message: string, code?: number, response?: AxiosResponse) {
    super(message);
    this.name = 'HttpError';
    this.code = code;
    this.response = response;
  }
}

/**
 * HTTP请求工具类
 */
export class HttpUtil {
  private static instance: HttpUtil;
  private axiosInstance: AxiosInstance;

  private constructor() {
    // 创建axios实例
    this.axiosInstance = axios.create({
      baseURL: 'http://localhost:4000',
      timeout: 10000,
      connectTimeout: 5000,
      readTimeout: 10000,
      headers: {
        'Content-Type': 'application/json',
        'authorization': 'customer-auto'
      }
    });

    this.setupInterceptors();
  }

  /**
   * 获取单例实例
   */
  public static getInstance(): HttpUtil {
    if (!HttpUtil.instance) {
      HttpUtil.instance = new HttpUtil();
    }
    return HttpUtil.instance;
  }

  /**
   * 设置拦截器
   */
  private setupInterceptors(): void {
    // 请求拦截器
    this.axiosInstance.interceptors.request.use(
      (config: InternalAxiosRequestConfig) => {
        console.info(TAG, `Request: ${config.method?.toUpperCase()} ${config.url}`);

        // 可以在这里添加token
        // config.headers['token'] = 'your-token';

        return config;
      },
      (error: AxiosError) => {
        console.error(TAG, `Request Error: ${error.message}`);
        return Promise.reject(error);
      }
    );

    // 响应拦截器
    this.axiosInstance.interceptors.response.use(
      (response: AxiosResponse) => {
        console.info(TAG, `Response: ${response.status} ${response.config.url}`);
        return response;
      },
      (error: AxiosError) => {
        console.error(TAG, `Response Error: ${error.message}`);
        return Promise.reject(this.handleError(error));
      }
    );
  }

  /**
   * 统一错误处理
   */
  private handleError(error: AxiosError): HttpError {
    let message = '网络请求失败';
    let code: number | undefined = undefined;

    if (error.response) {
      // 服务器响应了错误状态码
      const status = error.response.status;
      code = status;
      switch (status) {
        case 400:
          message = '请求参数错误';
          break;
        case 401:
          message = '未授权，请重新登录';
          break;
        case 403:
          message = '拒绝访问';
          break;
        case 404:
          message = '请求地址不存在';
          break;
        case 500:
          message = '服务器内部错误';
          break;
        default:
          message = `请求失败: ${status}`;
      }
    } else if (error.request) {
      // 请求已发出，但没有收到响应
      message = '网络连接失败';
    } else {
      // 其他错误
      message = error.message || '未知错误';
    }

    return new HttpError(message, code, error.response);
  }

  /**
   * GET请求
   */
  public async get<T = ESObject>(url: string, config?: HttpConfig): Promise<HttpResponse<T>> {
    try {
      const response: ESObject = await this.axiosInstance.get<T>(url, config);
      return this.handleResponse(response);
    } catch (error) {
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * POST请求
   */
  public async post<T = ESObject>(url: string, data?: ESObject, config?: HttpConfig): Promise<HttpResponse<T>> {
    try {
      const response: ESObject = await this.axiosInstance.post<T>(url, data, config);
      return this.handleResponse(response);
    } catch (error) {
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * PUT请求
   */
  public async put<T = ESObject>(url: string, data?: ESObject, config?: HttpConfig): Promise<HttpResponse<T>> {
    try {
      const response: ESObject = await this.axiosInstance.put<T>(url, data, config);
      return this.handleResponse(response);
    } catch (error) {
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * DELETE请求
   */
  public async delete<T = ESObject>(url: string, config?: HttpConfig): Promise<HttpResponse<T>> {
    try {
      const response: ESObject = await this.axiosInstance.delete<T>(url, config);
      return this.handleResponse(response);
    } catch (error) {
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 文件上传
   */
  public async upload<T = ESObject>(
    url: string,
    file: ArrayBuffer | string,
    options?: UploadOptions
  ): Promise<HttpResponse<T>> {
    try {
      const formData = new FormData();

      if (options?.filename && options?.type) {
        formData.append('file', file, {
          filename: options.filename,
          type: options.type
        });
      } else {
        formData.append('file', file);
      }

      const response: ESObject = await this.axiosInstance.post<T>(url, formData, {
        headers: { 'Content-Type': 'multipart/form-data' },
        context: options?.context,
        onUploadProgress: (progressEvent: AxiosProgressEvent): void => {
          if (options?.onProgress && progressEvent.loaded && progressEvent.total) {
            const progress = Math.ceil(progressEvent.loaded / progressEvent.total * 100);
            options.onProgress(progress);
          }
        }
      });

      return this.handleResponse(response);
    } catch (error) {
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 文件下载
   */
  public async download(
    url: string,
    filePath: string,
    options?: DownloadOptions
  ): Promise<HttpResponse<string>> {
    try {
      const response: ESObject = await this.axiosInstance.get<string>(url, {
        context: options?.context,
        filePath: filePath,
        onDownloadProgress: (progressEvent: AxiosProgressEvent): void => {
          if (options?.onProgress && progressEvent.loaded && progressEvent.total) {
            const progress = Math.ceil(progressEvent.loaded / progressEvent.total * 100);
            options.onProgress(progress);
          }
        }
      });

      return this.handleResponse(response);
    } catch (error) {
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 处理响应数据
   */
  private handleResponse<T>(response: ESObject): HttpResponse<T> {
    const axiosResponse: AxiosResponse<T> = response;
    return {
      code: axiosResponse.status,
      message: axiosResponse.statusText || 'success',
      data: axiosResponse.data,
      success: axiosResponse.status >= 200 && axiosResponse.status < 300
    };
  }

  /**
   * 设置默认配置
   */
  public setDefaults(config: AxiosRequestConfig): void {
    if (config.baseURL) {
      this.axiosInstance.defaults.baseURL = config.baseURL;
    }
    if (config.timeout) {
      this.axiosInstance.defaults.timeout = config.timeout;
    }
    if (config.headers) {
      // 逐个设置header而不是直接赋值整个headers对象
      const headers = config.headers as Record<string, string>;
      Object.keys(headers).forEach(key => {
        if (Reflect.has(headers, key)) {
          this.axiosInstance.defaults.headers[key] = headers[key];
        }
      });
    }
  }

  /**
   * 设置基础URL
   */
  public setBaseURL(baseURL: string): void {
    this.axiosInstance.defaults.baseURL = baseURL;
  }

  /**
   * 设置请求头
   */
  public setHeader(key: string, value: string): void {
    this.axiosInstance.defaults.headers[key] = value;
  }

  /**
   * 获取axios实例(用于高级用法)
   */
  public getAxiosInstance(): AxiosInstance {
    return this.axiosInstance;
  }
}

// 导出单例实例
export const httpUtil = HttpUtil.getInstance();