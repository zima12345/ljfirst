/*
 * 线程监控器
 * 提供实时监控线程状态、性能指标和资源使用情况
 */
import { ThreadManager } from './ThreadManager';
import {
  ThreadMonitorData,
  PerformanceMetrics,
  ThreadEvent,
  ThreadEventType,
  ThreadEventListener,
  ThreadError,
  ThreadType,
  TaskType,
  TaskPriority,
  AlertThresholds,
  HistoryDataPoint as ThreadHistoryDataPoint,
  AlertInfo as ThreadAlertInfo,
  MonitorConfig as ThreadMonitorConfig,
  AlertMessageData,
  CacheItem
} from './ThreadTypes';
import Logger from '../model/Logger';

const TAG: string = '[ThreadMonitor]';

/**
 * 监控配置
 */
export interface MonitorConfig {
  enabled: boolean;
  interval: number;
  maxHistorySize: number;
  alertThresholds: AlertThresholds;
  enableAlerts: boolean;
  enableHistory: boolean;
  enableMetrics: boolean;
}

/**
 * 历史数据点
 */
export interface HistoryDataPoint {
  timestamp: number;
  monitorData: ThreadMonitorData;
  performanceMetrics: PerformanceMetrics;
}

/**
 * 告警信息
 */
export interface AlertInfo {
  id: string;
  type: string;
  level: 'info' | 'warning' | 'error' | 'critical';
  message: string;
  timestamp: number;
  data: ESObject;
  resolved: boolean;
}

/**
 * 线程健康状态
 */
export interface ThreadHealth {
  overall: 'healthy' | 'warning' | 'critical';
  score: number; // 0-100
  issues: string[];
  recommendations: string[];
}

/**
 * 性能趋势信息
 */
export interface PerformanceTrend {
  trend: 'up' | 'down' | 'stable';
  change: number;
  data: number[];
}

/**
 * 线程监控器
 */
export class ThreadMonitor {
  private static instance: ThreadMonitor;
  private threadManager: ThreadManager;
  private config: MonitorConfig;
  private isRunning: boolean = false;
  private monitorTimer: number | null = null;
  
  // 数据存储
  private currentData: ThreadMonitorData | null = null;
  private currentMetrics: PerformanceMetrics | null = null;
  private history: HistoryDataPoint[] = [];
  private alerts: AlertInfo[] = [];
  private errors: ThreadError[] = [];
  
  // 事件监听
  private eventListeners: ThreadEventListener[] = [];
  
  // 统计计算
  private lastCalculation: number = 0;
  private calculationCache: Map<string, CacheItem> = new Map();

  private constructor(config?: Partial<MonitorConfig>) {
    this.config = this.mergeConfig(config);
    this.threadManager = ThreadManager.getInstance();
    this.setupEventListeners();
  }

  /**
   * 获取单例实例
   */
  public static getInstance(config?: Partial<MonitorConfig>): ThreadMonitor {
    if (!ThreadMonitor.instance) {
      ThreadMonitor.instance = new ThreadMonitor(config);
    }
    return ThreadMonitor.instance;
  }

  /**
   * 启动监控
   */
  public start(): void {
    if (!this.config.enabled || this.isRunning) {
      return;
    }

    this.isRunning = true;
    this.startMonitoring();
    Logger.info(TAG, 'Thread monitor started');
  }

  /**
   * 停止监控
   */
  public stop(): void {
    if (!this.isRunning) {
      return;
    }

    if (this.monitorTimer) {
      clearInterval(this.monitorTimer);
      this.monitorTimer = null;
    }

    this.isRunning = false;
    Logger.info(TAG, 'Thread monitor stopped');
  }

  /**
   * 获取当前监控数据
   */
  public getCurrentData(): ThreadMonitorData | null {
    return this.currentData;
  }

  /**
   * 获取当前性能指标
   */
  public getCurrentMetrics(): PerformanceMetrics | null {
    return this.currentMetrics;
  }

  /**
   * 获取历史数据
   */
  public getHistory(limit?: number): HistoryDataPoint[] {
    if (!this.config.enableHistory) {
      return [];
    }

    if (limit && limit > 0) {
      return this.history.slice(-limit);
    }
    return this.history;
  }

  /**
   * 获取告警信息
   */
  public getAlerts(activeOnly?: boolean): AlertInfo[] {
    if (!this.config.enableAlerts) {
      return [];
    }

    if (activeOnly) {
      return this.alerts.filter(alert => !alert.resolved);
    }
    return this.alerts;
  }

  /**
   * 获取错误信息
   */
  public getErrors(limit?: number): ThreadError[] {
    if (limit && limit > 0) {
      return this.errors.slice(-limit);
    }
    return this.errors;
  }

  /**
   * 获取线程健康状态
   */
  public getThreadHealth(): ThreadHealth {
    if (!this.currentData || !this.currentMetrics) {
      return {
        overall: 'warning',
        score: 0,
        issues: ['No monitoring data available'],
        recommendations: ['Start monitoring to get health status']
      };
    }

    const health: ThreadHealth = {
      overall: 'healthy',
      score: 100,
      issues: [],
      recommendations: []
    };

    // 检查错误率
    const errorRate: number = this.calculateErrorRate();
    if (errorRate > this.config.alertThresholds.errorRate) {
      health.issues.push(`High error rate: ${errorRate.toFixed(1)}%`);
      health.recommendations.push('Review failed tasks and fix underlying issues');
      health.score -= 20;
    }

    // 检查CPU使用率
    const cpuUsage: number = this.currentMetrics.resourceUtilization.cpu;
    if (cpuUsage > this.config.alertThresholds.cpuUsage) {
      health.issues.push(`High CPU usage: ${cpuUsage.toFixed(1)}%`);
      health.recommendations.push('Consider reducing concurrent tasks or optimizing task logic');
      health.score -= 15;
    }

    // 检查内存使用率
    const memoryUsage: number = this.currentMetrics.resourceUtilization.memory;
    if (memoryUsage > this.config.alertThresholds.memoryUsage) {
      health.issues.push(`High memory usage: ${memoryUsage.toFixed(1)}%`);
      health.recommendations.push('Monitor memory leaks and optimize memory usage');
      health.score -= 15;
    }

    // 检查响应时间
    const avgResponseTime: number = this.currentData.averageExecutionTime;
    if (avgResponseTime > this.config.alertThresholds.responseTime) {
      health.issues.push(`Slow response time: ${avgResponseTime.toFixed(0)}ms`);
      health.recommendations.push('Optimize task processing logic or increase thread pool size');
      health.score -= 10;
    }

    // 检查线程状态
    const totalWorkers: number = this.currentData.totalWorkers;
    const errorWorkers: number = this.currentData.errorWorkers;
    if (totalWorkers > 0 && (errorWorkers / totalWorkers) > 0.2) {
      health.issues.push(`High worker error rate: ${((errorWorkers / totalWorkers) * 100).toFixed(1)}%`);
      health.recommendations.push('Check worker script errors and restart failed workers');
      health.score -= 20;
    }

    // 确定整体状态
    if (health.score >= 80) {
      health.overall = 'healthy';
    } else if (health.score >= 60) {
      health.overall = 'warning';
    } else {
      health.overall = 'critical';
    }

    return health;
  }

  /**
   * 获取性能趋势
   */
  public getPerformanceTrend(metric: string, duration: number = 300000): PerformanceTrend {
    const now: number = Date.now();
    const relevantHistory: HistoryDataPoint[] = this.history.filter(
      point => now - point.timestamp <= duration
    );

    if (relevantHistory.length < 2) {
      const stableTrend: PerformanceTrend = {
        trend: 'stable',
        change: 0,
        data: []
      };
      return stableTrend;
    }

    const data: number[] = relevantHistory.map(point => {
      switch (metric) {
        case 'cpu':
          return point.performanceMetrics.resourceUtilization.cpu;
        case 'memory':
          return point.performanceMetrics.resourceUtilization.memory;
        case 'throughput':
          return point.performanceMetrics.throughputPerSecond;
        case 'errorRate':
          return this.calculateErrorRateFromData(point.monitorData);
        default:
          return 0;
      }
    });

    const firstValue: number = data[0];
    const lastValue: number = data[data.length - 1];
    const change: number = lastValue - firstValue;
    const changePercent: number = firstValue > 0 ? (change / firstValue) * 100 : 0;

    let trend: 'up' | 'down' | 'stable' = 'stable';
    if (Math.abs(changePercent) > 5) {
      trend = changePercent > 0 ? 'up' : 'down';
    }

    const resultTrend: PerformanceTrend = {
      trend,
      change: changePercent,
      data
    };
    return resultTrend;
  }

  /**
   * 清除历史数据
   */
  public clearHistory(): void {
    this.history = [];
    Logger.info(TAG, 'Monitor history cleared');
  }

  /**
   * 清除告警
   */
  public clearAlerts(): void {
    this.alerts = [];
    Logger.info(TAG, 'Monitor alerts cleared');
  }

  /**
   * 解决告警
   */
  public resolveAlert(alertId: string): boolean {
    const alert: AlertInfo | undefined = this.alerts.find(a => a.id === alertId);
    if (alert) {
      alert.resolved = true;
      Logger.info(TAG, `Alert ${alertId} resolved`);
      return true;
    }
    return false;
  }

  /**
   * 合并配置
   */
  private mergeConfig(config?: Partial<MonitorConfig>): MonitorConfig {
    const thresholds: AlertThresholds = {
      errorRate: config?.alertThresholds?.errorRate || 10,
      cpuUsage: config?.alertThresholds?.cpuUsage || 80,
      memoryUsage: config?.alertThresholds?.memoryUsage || 85,
      taskTimeout: config?.alertThresholds?.taskTimeout || 5000,
      queueSize: config?.alertThresholds?.queueSize || 100,
      responseTime: config?.alertThresholds?.responseTime || 3000
    };
    
    const mergedConfig: MonitorConfig = {
      enabled: config?.enabled !== undefined ? config.enabled : true,
      interval: config?.interval || 5000,
      maxHistorySize: config?.maxHistorySize || 100,
      alertThresholds: thresholds,
      enableAlerts: config?.enableAlerts !== undefined ? config.enableAlerts : true,
      enableHistory: config?.enableHistory !== undefined ? config.enableHistory : true,
      enableMetrics: config?.enableMetrics !== undefined ? config.enableMetrics : true
    };
    
    return mergedConfig;
  }

  /**
   * 设置事件监听
   */
  private setupEventListeners(): void {
    this.threadManager.addEventListener((event: ThreadEvent) => {
      this.handleThreadEvent(event);
    });
  }

  /**
   * 处理线程事件
   */
  private handleThreadEvent(event: ThreadEvent): void {
    // 记录错误事件
    if (event.type === ThreadEventType.WORKER_ERROR || 
        event.type === ThreadEventType.TASK_FAILED) {
      this.recordError(event);
    }

    // 性能警告
    if (event.type === ThreadEventType.PERFORMANCE_WARNING) {
      this.handlePerformanceWarning(event);
    }

    // 转发事件
    this.emitEvent(event);
  }

  /**
   * 记录错误
   */
  private recordError(event: ThreadEvent): void {
    const error: ThreadError = {
      code: event.type,
      message: event.data.error || 'Unknown error',
      threadId: event.threadId,
      taskId: event.taskId,
      timestamp: event.timestamp,
      stackTrace: event.data.stackTrace
    };

    this.errors.push(error);
    
    // 限制错误记录数量
    if (this.errors.length > 1000) {
      this.errors = this.errors.slice(-500);
    }
  }

  /**
   * 处理性能警告
   */
  private handlePerformanceWarning(event: ThreadEvent): void {
    if (!this.config.enableAlerts) {
      return;
    }

    const alert: AlertInfo = {
      id: `alert_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`,
      type: event.data.type || 'performance_warning',
      level: 'warning',
      message: this.getAlertMessage(event.data),
      timestamp: event.timestamp,
      data: event.data,
      resolved: false
    };

    this.alerts.push(alert);
    
    // 限制告警数量
    if (this.alerts.length > 100) {
      this.alerts = this.alerts.slice(-50);
    }
  }

  /**
   * 获取告警消息
   */
  private getAlertMessage(data: AlertMessageData): string {
    switch (data.type) {
      case 'high_error_rate':
        return `High error rate detected: ${data.errorRate}% (threshold: ${data.threshold}%)`;
      case 'high_cpu_usage':
        return `High CPU usage detected: ${data.cpuUsage}% (threshold: ${data.threshold}%)`;
      case 'high_memory_usage':
        return `High memory usage detected: ${data.memoryUsage}% (threshold: ${data.threshold}%)`;
      case 'slow_response':
        return `Slow response time detected: ${data.responseTime}ms (threshold: ${data.threshold}ms)`;
      default:
        return 'Performance warning detected';
    }
  }

  /**
   * 启动监控
   */
  private startMonitoring(): void {
    this.monitorTimer = setInterval(() => {
      this.collectData();
      this.analyzeData();
      this.checkAlerts();
    }, this.config.interval);
  }

  /**
   * 收集数据
   */
  private collectData(): void {
    this.currentData = this.threadManager.getMonitorData();
    this.currentMetrics = this.threadManager.getPerformanceMetrics();

    // 添加到历史记录
    if (this.config.enableHistory) {
      this.addToHistory();
    }
  }

  /**
   * 分析数据
   */
  private analyzeData(): void {
    if (!this.config.enableMetrics || !this.currentData || !this.currentMetrics) {
      return;
    }

    // 计算缓存键
    const cacheKey: string = `analysis_${Math.floor(Date.now() / 60000)}`;
    
    // 检查缓存
    if (this.calculationCache.has(cacheKey)) {
      return;
    }

    // 执行分析
    const analysis: CacheItem = {
      timestamp: Date.now(),
      errorRate: this.calculateErrorRate(),
      throughput: this.calculateThroughput(),
      efficiency: this.calculateEfficiency(),
      stability: this.calculateStability()
    };

    this.calculationCache.set(cacheKey, analysis);
    
    // 清理旧缓存
    this.cleanupCache();
  }

  /**
   * 检查告警
   */
  private checkAlerts(): void {
    if (!this.config.enableAlerts || !this.currentData || !this.currentMetrics) {
      return;
    }

    const errorRate: number = this.calculateErrorRate();
    const cpuUsage: number = this.currentMetrics.resourceUtilization.cpu;
    const memoryUsage: number = this.currentMetrics.resourceUtilization.memory;
    const responseTime: number = this.currentData.averageExecutionTime;

    // 检查各项阈值
    if (errorRate > this.config.alertThresholds.errorRate) {
      this.createAlert('high_error_rate', 'error', { errorRate, threshold: this.config.alertThresholds.errorRate });
    }

    if (cpuUsage > this.config.alertThresholds.cpuUsage) {
      this.createAlert('high_cpu_usage', 'warning', { cpuUsage, threshold: this.config.alertThresholds.cpuUsage });
    }

    if (memoryUsage > this.config.alertThresholds.memoryUsage) {
      this.createAlert('high_memory_usage', 'warning', { memoryUsage, threshold: this.config.alertThresholds.memoryUsage });
    }

    if (responseTime > this.config.alertThresholds.responseTime) {
      this.createAlert('slow_response', 'warning', { responseTime, threshold: this.config.alertThresholds.responseTime });
    }
  }

  /**
   * 创建告警
   */
  private createAlert(type: string, level: 'info' | 'warning' | 'error' | 'critical', data: ESObject): void {
    // 避免重复告警
    const existingAlert: AlertInfo | undefined = this.alerts.find(
      alert => alert.type === type && !alert.resolved && 
      Date.now() - alert.timestamp < 60000 // 1分钟内不重复
    );

    if (existingAlert) {
      return;
    }

    const alertData: AlertMessageData = {
      type: type,
      errorRate: data.errorRate,
      cpuUsage: data.cpuUsage,
      memoryUsage: data.memoryUsage,
      responseTime: data.responseTime,
      threshold: data.threshold
    };

    const alert: AlertInfo = {
      id: `alert_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`,
      type,
      level,
      message: this.getAlertMessage(alertData),
      timestamp: Date.now(),
      data,
      resolved: false
    };

    this.alerts.push(alert);
  }

  /**
   * 添加到历史记录
   */
  private addToHistory(): void {
    if (!this.currentData || !this.currentMetrics) {
      return;
    }

    const historyPoint: HistoryDataPoint = {
      timestamp: Date.now(),
      monitorData: this.currentData,
      performanceMetrics: this.currentMetrics
    };

    this.history.push(historyPoint);

    // 限制历史记录大小
    if (this.history.length > this.config.maxHistorySize) {
      this.history = this.history.slice(-this.config.maxHistorySize);
    }
  }

  /**
   * 计算错误率
   */
  private calculateErrorRate(): number {
    if (!this.currentData || this.currentData.totalTasks === 0) {
      return 0;
    }
    return (this.currentData.failedTasks / this.currentData.totalTasks) * 100;
  }

  /**
   * 从数据计算错误率
   */
  private calculateErrorRateFromData(data: ThreadMonitorData): number {
    if (data.totalTasks === 0) {
      return 0;
    }
    return (data.failedTasks / data.totalTasks) * 100;
  }

  /**
   * 计算吞吐量
   */
  private calculateThroughput(): number {
    if (!this.currentMetrics) {
      return 0;
    }
    return this.currentMetrics.throughputPerSecond;
  }

  /**
   * 计算效率
   */
  private calculateEfficiency(): number {
    if (!this.currentData || this.currentData.totalWorkers === 0) {
      return 0;
    }
    return (this.currentData.activeWorkers / this.currentData.totalWorkers) * 100;
  }

  /**
   * 计算稳定性
   */
  private calculateStability(): number {
    if (this.history.length < 2) {
      return 100;
    }

    const recentHistory: HistoryDataPoint[] = this.history.slice(-10);
    const errorRates: number[] = recentHistory.map(point => this.calculateErrorRateFromData(point.monitorData));
    
    // 计算错误率方差
    const avgErrorRate: number = errorRates.reduce((sum, rate) => sum + rate, 0) / errorRates.length;
    const variance: number = errorRates.reduce((sum, rate) => sum + Math.pow(rate - avgErrorRate, 2), 0) / errorRates.length;
    
    // 转换为稳定性分数 (0-100)
    const stability: number = Math.max(0, 100 - Math.sqrt(variance) * 10);
    return stability;
  }

  /**
   * 清理缓存
   */
  private cleanupCache(): void {
    const now: number = Date.now();
    for (const entry of this.calculationCache.entries()) {
      const key: string = entry[0];
      const value: CacheItem = entry[1];
      if (now - value.timestamp > 300000) { // 5分钟
        this.calculationCache.delete(key);
      }
    }
  }

  /**
   * 发送事件
   */
  private emitEvent(event: ThreadEvent): void {
    for (const listener of this.eventListeners) {
      try {
        listener(event);
      } catch (error) {
        Logger.error(TAG, `Event listener error: ${error}`);
      }
    }
  }

  /**
   * 添加事件监听器
   */
  public addEventListener(listener: ThreadEventListener): void {
    this.eventListeners.push(listener);
  }

  /**
   * 移除事件监听器
   */
  public removeEventListener(listener: ThreadEventListener): void {
    const index: number = this.eventListeners.indexOf(listener);
    if (index > -1) {
      this.eventListeners.splice(index, 1);
    }
  }
}

// 导出单例实例
export const threadMonitor: ThreadMonitor = ThreadMonitor.getInstance(); 