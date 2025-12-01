/*
 * TaskPool管理器
 * 管理计算密集型任务的执行、取消和监控
 */
import { taskpool, Stack } from '@kit.ArkTS';
import {
  ThreadTask,
  TaskResult,
  TaskPoolConfig,
  TaskPoolInfo,
  ThreadEventType,
  ThreadEvent,
  ThreadEventListener,
  TaskPriority,
  TaskType,
  ThreadType,
  DEFAULT_TASKPOOL_CONFIG,
  generateTaskId,
  getTaskPriorityWeight,
  isTaskTimeout,
  calculateExecutionTime,
  TaskPoolStatistics,
  DataTransformResult,
  IndexValuePair,
  CustomTaskResult
} from './ThreadTypes';
import Logger from '../model/Logger';

// 并发函数声明 - 必须在类外部定义
function encryptionFunction(data: ESObject): ESObject {
  "use concurrent"
  // 模拟加密处理
  const encrypted = JSON.stringify(data);
  return { encrypted: encrypted, timestamp: Date.now() };
}

function decryptionFunction(data: ESObject): ESObject {
  "use concurrent"
  // 模拟解密处理
  if (typeof data === 'string') {
    try {
      return JSON.parse(data);
    } catch {
      return { decrypted: data };
    }
  }
  return data;
}

function transformationFunction(data: ESObject): DataTransformResult {
  "use concurrent"
  // 模拟数据转换处理
  if (Array.isArray(data)) {
    const transformedArray: DataTransformResult = { 
      type: 'array',
      length: data.length,
      data: data.map((item: ESObject, index: number): IndexValuePair => {
        const pair: IndexValuePair = { index, value: item };
        return pair;
      })
    };
    return transformedArray;
  } else if (typeof data === 'object') {
    const transformedObject: DataTransformResult = {
      type: 'object',
      keys: Object.keys(data),
      transformed: data
    };
    return transformedObject;
  } else {
    const transformedPrimitive: DataTransformResult = {
      type: typeof data,
      value: data,
      transformed: true
    };
    return transformedPrimitive;
  }
}

function customFunction(data: ESObject): CustomTaskResult {
  "use concurrent"
  // 模拟自定义处理
  const result: CustomTaskResult = {
    input: data,
    output: `Processed at ${Date.now()}`
  };
  return result;
}

const TAG: string = '[TaskPoolManager]';

/**
 * TaskPool任务包装类
 */
class TaskWrapper {
  public task: ThreadTask;
  public taskpoolTask: taskpool.Task | null = null;
  public startTime: number = 0;
  public retryCount: number = 0;
  public isCancelled: boolean = false;

  constructor(task: ThreadTask) {
    this.task = task;
  }

  /**
   * 标记为已取消
   */
  public cancel(): void {
    this.isCancelled = true;
    if (this.taskpoolTask) {
      try {
        taskpool.cancel(this.taskpoolTask);
        Logger.info(TAG, `Task ${this.task.id} cancelled successfully`);
      } catch (error) {
        Logger.error(TAG, `Failed to cancel task ${this.task.id}: ${error}`);
      }
    }
  }

  /**
   * 检查是否可以重试
   */
  public canRetry(): boolean {
    const maxRetries: number = this.task.retryCount || 0;
    return this.retryCount < maxRetries && !this.isCancelled;
  }

  /**
   * 增加重试次数
   */
  public incrementRetry(): void {
    this.retryCount++;
  }
}

/**
 * TaskPool管理器
 */
export class TaskPoolManager {
  private static instance: TaskPoolManager;
  private config: TaskPoolConfig;
  private activeTasks: Map<string, TaskWrapper> = new Map();
  private taskQueue: TaskWrapper[] = [];
  private taskStack: Stack<taskpool.Task> = new Stack();
  private eventListeners: ThreadEventListener[] = [];
  private isInitialized: boolean = false;
  
  // 统计信息
  private statistics: TaskPoolStatistics = {
    totalTasksSubmitted: 0,
    totalTasksCompleted: 0,
    totalTasksFailed: 0,
    totalTasksCancelled: 0,
    averageExecutionTime: 0,
    peakConcurrency: 0
  };

  private constructor(config?: Partial<TaskPoolConfig>) {
    this.config = {
      maxConcurrency: config?.maxConcurrency || DEFAULT_TASKPOOL_CONFIG.maxConcurrency,
      taskTimeout: config?.taskTimeout || DEFAULT_TASKPOOL_CONFIG.taskTimeout,
      enableRetry: config?.enableRetry !== undefined ? config.enableRetry : DEFAULT_TASKPOOL_CONFIG.enableRetry,
      maxRetryCount: config?.maxRetryCount || DEFAULT_TASKPOOL_CONFIG.maxRetryCount,
      retryDelay: config?.retryDelay || DEFAULT_TASKPOOL_CONFIG.retryDelay
    };
  }

  /**
   * 获取单例实例
   */
  public static getInstance(config?: Partial<TaskPoolConfig>): TaskPoolManager {
    if (!TaskPoolManager.instance) {
      TaskPoolManager.instance = new TaskPoolManager(config);
    }
    return TaskPoolManager.instance;
  }

  /**
   * 初始化TaskPool管理器
   */
  public async initialize(): Promise<boolean> {
    if (this.isInitialized) {
      return true;
    }

    try {
      this.isInitialized = true;
      Logger.info(TAG, 'TaskPool manager initialized successfully');
      return true;
    } catch (error) {
      Logger.error(TAG, `Failed to initialize TaskPool manager: ${error}`);
      return false;
    }
  }

  /**
   * 提交任务
   */
  public async submitTask(task: ThreadTask): Promise<boolean> {
    if (!this.isInitialized) {
      Logger.error(TAG, 'TaskPool manager not initialized');
      return false;
    }

    const wrapper: TaskWrapper = new TaskWrapper(task);
    this.statistics.totalTasksSubmitted++;

    // 检查并发限制
    if (this.activeTasks.size >= this.config.maxConcurrency) {
      this.addTaskToQueue(wrapper);
      return true;
    }

    // 立即执行任务
    return await this.executeTask(wrapper);
  }

  /**
   * 执行任务
   */
  private async executeTask(wrapper: TaskWrapper): Promise<boolean> {
    if (wrapper.isCancelled) {
      return false;
    }

    try {
      const task: ThreadTask = wrapper.task;
      wrapper.startTime = Date.now();
      task.startedAt = wrapper.startTime;

      // 添加到活动任务列表
      this.activeTasks.set(task.id, wrapper);
      
      // 更新峰值并发数
      if (this.activeTasks.size > this.statistics.peakConcurrency) {
        this.statistics.peakConcurrency = this.activeTasks.size;
      }

      // 发送任务开始事件
      this.emitEvent(ThreadEventType.TASK_STARTED, {
        taskId: task.id,
        taskType: task.type,
        priority: task.priority
      });

      // 根据任务类型选择执行方式
      let result: ESObject;
      
      if (task.type === TaskType.DATA_ENCRYPTION) {
        result = await this.executeEncryptionTask(wrapper);
      } else if (task.type === TaskType.DATA_DECRYPTION) {
        result = await this.executeDecryptionTask(wrapper);
      } else if (task.type === TaskType.DATA_TRANSFORMATION) {
        result = await this.executeTransformationTask(wrapper);
      } else {
        result = await this.executeCustomTask(wrapper);
      }

      // 处理任务完成
      await this.handleTaskCompletion(wrapper, result);
      return true;

    } catch (error) {
      // 处理任务失败
      await this.handleTaskFailure(wrapper, error);
      return false;
    }
  }

  /**
   * 执行加密任务
   */
  private async executeEncryptionTask(wrapper: TaskWrapper): Promise<ESObject> {
    const task: ThreadTask = wrapper.task;

    // 创建并执行TaskPool任务
    const taskpoolTask: taskpool.Task = new taskpool.Task(encryptionFunction, task.payload);
    wrapper.taskpoolTask = taskpoolTask;
    this.taskStack.push(taskpoolTask);

    const result: ESObject = await taskpool.execute(taskpoolTask);
    this.taskStack.pop();
    
    return result;
  }

  /**
   * 执行解密任务
   */
  private async executeDecryptionTask(wrapper: TaskWrapper): Promise<ESObject> {
    const task: ThreadTask = wrapper.task;

    // 创建并执行TaskPool任务
    const taskpoolTask: taskpool.Task = new taskpool.Task(decryptionFunction, task.payload);
    wrapper.taskpoolTask = taskpoolTask;
    this.taskStack.push(taskpoolTask);

    const result: ESObject = await taskpool.execute(taskpoolTask);
    this.taskStack.pop();
    
    return result;
  }

  /**
   * 执行数据转换任务
   */
  private async executeTransformationTask(wrapper: TaskWrapper): Promise<ESObject> {
    const task: ThreadTask = wrapper.task;

    // 创建并执行TaskPool任务
    const taskpoolTask: taskpool.Task = new taskpool.Task(transformationFunction, task.payload);
    wrapper.taskpoolTask = taskpoolTask;
    this.taskStack.push(taskpoolTask);

    const result: ESObject = await taskpool.execute(taskpoolTask);
    this.taskStack.pop();
    
    return result;
  }

  /**
   * 执行自定义任务
   */
  private async executeCustomTask(wrapper: TaskWrapper): Promise<ESObject> {
    const task: ThreadTask = wrapper.task;

    // 使用直接执行方式
    const result: ESObject = await taskpool.execute(customFunction, task.payload);
    
    return result;
  }

  /**
   * 处理任务完成
   */
  private async handleTaskCompletion(wrapper: TaskWrapper, result: ESObject): Promise<void> {
    const task: ThreadTask = wrapper.task;
    const endTime: number = Date.now();
    const executionTime: number = calculateExecutionTime(wrapper.startTime, endTime);

    // 更新统计信息
    this.statistics.totalTasksCompleted++;
    this.updateAverageExecutionTime(executionTime);

    // 创建结果对象
    const taskResult: TaskResult = {
      success: true,
      data: result,
      executionTime: executionTime,
      threadType: ThreadType.TASKPOOL
    };

    // 调用任务回调
    if (task.callback) {
      task.callback(taskResult);
    }

    // 发送任务完成事件
    this.emitEvent(ThreadEventType.TASK_COMPLETED, {
      taskId: task.id,
      executionTime: executionTime,
      result: result
    });

    // 更新任务状态
    task.completedAt = endTime;

    // 清理任务
    this.activeTasks.delete(task.id);

    // 处理队列中的下一个任务
    await this.processTaskQueue();

    Logger.info(TAG, `Task ${task.id} completed in ${executionTime}ms`);
  }

  /**
   * 处理任务失败
   */
  private async handleTaskFailure(wrapper: TaskWrapper, error: Error): Promise<void> {
    const task: ThreadTask = wrapper.task;

    // 检查是否可以重试
    if (this.config.enableRetry && wrapper.canRetry()) {
      wrapper.incrementRetry();
      
      Logger.warn(TAG, `Task ${task.id} failed, retrying (${wrapper.retryCount}/${task.retryCount || 0}): ${error.message}`);
      
      // 延迟重试
      setTimeout(async () => {
        if (!wrapper.isCancelled) {
          await this.executeTask(wrapper);
        }
      }, this.config.retryDelay);
      
      return;
    }

    // 更新统计信息
    this.statistics.totalTasksFailed++;

    // 创建失败结果
    const taskResult: TaskResult = {
      success: false,
      error: error.message,
      threadType: ThreadType.TASKPOOL
    };

    // 调用任务回调
    if (task.callback) {
      task.callback(taskResult);
    }

    // 发送任务失败事件
    this.emitEvent(ThreadEventType.TASK_FAILED, {
      taskId: task.id,
      error: error.message,
      retryCount: wrapper.retryCount
    });

    // 清理任务
    this.activeTasks.delete(task.id);

    // 处理队列中的下一个任务
    await this.processTaskQueue();

    Logger.error(TAG, `Task ${task.id} failed: ${error.message}`);
  }

  /**
   * 取消任务
   */
  public cancelTask(taskId: string): boolean {
    // 检查活动任务
    const activeWrapper: TaskWrapper | undefined = this.activeTasks.get(taskId);
    if (activeWrapper) {
      activeWrapper.cancel();
      this.activeTasks.delete(taskId);
      this.statistics.totalTasksCancelled++;
      
      Logger.info(TAG, `Active task ${taskId} cancelled`);
      return true;
    }

    // 检查队列中的任务
    const queueIndex: number = this.taskQueue.findIndex(wrapper => wrapper.task.id === taskId);
    if (queueIndex > -1) {
      const wrapper: TaskWrapper = this.taskQueue[queueIndex];
      wrapper.cancel();
      this.taskQueue.splice(queueIndex, 1);
      this.statistics.totalTasksCancelled++;
      
      Logger.info(TAG, `Queued task ${taskId} cancelled`);
      return true;
    }

    return false;
  }

  /**
   * 取消最后一个任务
   */
  public cancelLastTask(): boolean {
    if (!this.taskStack.isEmpty()) {
      try {
        const task: taskpool.Task = this.taskStack.peek();
        taskpool.cancel(task);
        this.taskStack.pop();
        this.statistics.totalTasksCancelled++;
        
        Logger.info(TAG, 'Last task cancelled successfully');
        return true;
      } catch (error) {
        Logger.error(TAG, `Failed to cancel last task: ${error}`);
        return false;
      }
    }
    return false;
  }

  /**
   * 添加任务到队列
   */
  private addTaskToQueue(wrapper: TaskWrapper): void {
    // 按优先级插入队列
    const priority: number = getTaskPriorityWeight(wrapper.task.priority);
    let insertIndex: number = this.taskQueue.length;

    for (let i = 0; i < this.taskQueue.length; i++) {
      const queueTaskPriority: number = getTaskPriorityWeight(this.taskQueue[i].task.priority);
      if (priority > queueTaskPriority) {
        insertIndex = i;
        break;
      }
    }

    this.taskQueue.splice(insertIndex, 0, wrapper);
    Logger.info(TAG, `Task ${wrapper.task.id} added to queue at position ${insertIndex}`);
  }

  /**
   * 处理队列中的任务
   */
  private async processTaskQueue(): Promise<void> {
    if (this.taskQueue.length === 0 || this.activeTasks.size >= this.config.maxConcurrency) {
      return;
    }

    const wrapper: TaskWrapper | undefined = this.taskQueue.shift();
    if (!wrapper) {
      return;
    }

    // 检查任务是否超时
    if (isTaskTimeout(wrapper.task, Date.now())) {
      if (wrapper.task.callback) {
        const timeoutResult: TaskResult = {
          success: false,
          error: 'Task timeout in queue',
          threadType: ThreadType.TASKPOOL
        };
        wrapper.task.callback(timeoutResult);
      }
      // 继续处理下一个任务
      await this.processTaskQueue();
      return;
    }

    // 执行任务
    await this.executeTask(wrapper);
  }

  /**
   * 获取TaskPool信息
   */
  public getTaskPoolInfo(): TaskPoolInfo {
    return {
      activeTaskCount: this.activeTasks.size,
      queuedTaskCount: this.taskQueue.length,
      completedTaskCount: this.statistics.totalTasksCompleted,
      errorTaskCount: this.statistics.totalTasksFailed,
      maxConcurrency: this.config.maxConcurrency
    };
  }

  /**
   * 获取统计信息
   */
  public getStatistics(): Record<string, number> {
    return {
      "totalTasksSubmitted": this.statistics.totalTasksSubmitted,
      "totalTasksCompleted": this.statistics.totalTasksCompleted,
      "totalTasksFailed": this.statistics.totalTasksFailed,
      "totalTasksCancelled": this.statistics.totalTasksCancelled,
      "averageExecutionTime": this.statistics.averageExecutionTime,
      "peakConcurrency": this.statistics.peakConcurrency,
      "activeTaskCount": this.activeTasks.size,
      "queuedTaskCount": this.taskQueue.length,
      "successRate": this.statistics.totalTasksSubmitted > 0 ?
        (this.statistics.totalTasksCompleted / this.statistics.totalTasksSubmitted) * 100 : 0
    };
  }

  /**
   * 更新平均执行时间
   */
  private updateAverageExecutionTime(executionTime: number): void {
    const totalCompleted: number = this.statistics.totalTasksCompleted;
    if (totalCompleted === 1) {
      this.statistics.averageExecutionTime = executionTime;
    } else {
      this.statistics.averageExecutionTime = 
        ((this.statistics.averageExecutionTime * (totalCompleted - 1)) + executionTime) / totalCompleted;
    }
  }

  /**
   * 清空任务队列
   */
  public clearQueue(): number {
    const clearedCount: number = this.taskQueue.length;
    
    // 通知所有排队任务被取消
    for (const wrapper of this.taskQueue) {
      if (wrapper.task.callback) {
        const clearResult: TaskResult = {
          success: false,
          error: 'Task queue cleared',
          threadType: ThreadType.TASKPOOL
        };
        wrapper.task.callback(clearResult);
      }
    }
    
    this.taskQueue = [];
    this.statistics.totalTasksCancelled += clearedCount;
    
    Logger.info(TAG, `Cleared ${clearedCount} tasks from queue`);
    return clearedCount;
  }

  /**
   * 销毁TaskPool管理器
   */
  public destroy(): void {
    // 取消所有活动任务
    for (const wrapper of this.activeTasks.values()) {
      wrapper.cancel();
    }
    this.activeTasks.clear();

    // 清空任务队列
    this.clearQueue();

    // 清空任务栈
    while (!this.taskStack.isEmpty()) {
      try {
        const task: taskpool.Task = this.taskStack.pop();
        taskpool.cancel(task);
      } catch (error) {
        Logger.error(TAG, `Error cancelling task during destroy: ${error}`);
      }
    }

    this.isInitialized = false;
    Logger.info(TAG, 'TaskPool manager destroyed');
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

  /**
   * 发送事件
   */
  private emitEvent(type: ThreadEventType, data: ESObject): void {
    const event: ThreadEvent = {
      type: type,
      timestamp: Date.now(),
      data: data
    };

    for (const listener of this.eventListeners) {
      try {
        listener(event);
      } catch (error) {
        Logger.error(TAG, `Event listener error: ${error}`);
      }
    }
  }
}

// 导出单例实例
export const taskPoolManager: TaskPoolManager = TaskPoolManager.getInstance(); 